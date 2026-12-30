import 'dart:async';
import 'dart:io';

import '../../core/errors.dart';
import '../../data/models/lyrics.dart';
import '../../data/models/track.dart';
import '../../data/remote/error_mapper.dart';
import '../../state/play_queue_notifier.dart';
import '../../state/playback_state_notifier.dart';
import 'audio_engine.dart';
import 'audio_focus_manager.dart';
import 'source_resolver.dart';

typedef LyricFetcher = Future<String?> Function(String trackId);

/// 播放协调器：串联队列 / 播放状态 / 音频引擎 / 音源解析 / 音频焦点。
///
/// 关键约束（FR-07 / NFR-07）：切歌使用递增请求序号，异步解析与装载完成后
/// 若序号已过期则丢弃结果，避免慢请求覆盖新曲目。
class PlaybackCoordinator implements PlaybackDelegate {
  PlaybackCoordinator({
    required AudioEngine engine,
    required PlayQueueNotifier queue,
    required PlaybackStateNotifier playback,
    required TrackSourceResolver sourceResolver,
    AudioFocusManager? focusManager,
    this.onlineLyricFetcher,
    this.onTrackStarted,
    this.previousRestartThreshold = const Duration(seconds: 3),
  })  : _engine = engine,
        _queue = queue,
        _playback = playback,
        _sourceResolver = sourceResolver,
        _focusManager = focusManager;

  static const double _duckVolume = 0.3;

  final AudioEngine _engine;
  final PlayQueueNotifier _queue;
  final PlaybackStateNotifier _playback;
  final TrackSourceResolver _sourceResolver;
  final AudioFocusManager? _focusManager;
  final LyricFetcher? onlineLyricFetcher;
  final void Function(Track track)? onTrackStarted;
  final Duration previousRestartThreshold;

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  StreamSubscription<AudioFocusEvent>? _focusSubscription;

  int _requestSeq = 0;
  int _lyricSeq = 0;
  String? _loadedTrackId;
  bool _pausedByFocus = false;
  bool _ducked = false;
  bool _handlingCompletion = false;
  bool _started = false;
  bool _disposed = false;

  String? get loadedTrackId => _loadedTrackId;

  void start() {
    if (_started || _disposed) return;
    _started = true;
    _subscriptions.add(_engine.stateStream.listen(_onEngineState));
    _subscriptions.add(_engine.positionStream.listen(_onPosition));
    _subscriptions.add(_engine.durationStream.listen(_onDuration));
    _subscriptions.add(_engine.bufferedStream.listen(_onBuffered));
    _subscriptions.add(_engine.errorStream.listen(_onEngineError));
    _queue.addListener(_onQueueChanged);
    final focus = _focusManager;
    if (focus != null) {
      _focusSubscription = focus.events.listen(_onFocusEvent);
      unawaited(focus.configure().catchError((Object _) {
        // 平台不支持音频会话时静默降级，不影响播放。
      }));
    }
    _syncEngineQueue();
    _syncEngineModes();
  }

  // ---- 队列变更 -> 引擎（通知栏队列与循环/随机模式） ----

  void _onQueueChanged() {
    _syncEngineQueue();
    _syncEngineModes();
  }

  void _syncEngineQueue() {
    _engine.engineUpdateQueue(
      [for (final track in _queue.items) NowPlayingInfo.fromTrack(track)],
      _queue.currentIndex,
    );
  }

  void _syncEngineModes() {
    final repeatOne = _queue.mode == PlayMode.repeatOne;
    final shuffle = _queue.mode == PlayMode.shuffle;
    unawaited(_engine.engineSetLoopOne(repeatOne).catchError((Object _) {}));
    _engine.engineUpdateModes(repeatOne: repeatOne, shuffle: shuffle);
  }

  // ---- 对外播控 API ----

  /// 以新队列开始播放（如点击歌单 / 歌曲列表中的某一首）。
  Future<void> playTracks(List<Track> tracks, {int startIndex = 0}) async {
    if (tracks.isEmpty || _disposed) return;
    _queue.replaceQueue(tracks, startIndex: startIndex);
    final track = _queue.currentTrack;
    if (track == null) return;
    await _loadTrack(track, autoPlay: true);
  }

  /// 点击队列中的某一项。
  Future<void> playFromQueue(int index) async {
    if (_disposed || index < 0 || index >= _queue.items.length) return;
    final track = _queue.items[index];
    if (index == _queue.currentIndex && _loadedTrackId == track.id) {
      if (_playback.status == PlaybackStatus.error ||
          _playback.status == PlaybackStatus.stopped ||
          _playback.status == PlaybackStatus.idle) {
        await _loadTrack(track, autoPlay: true);
      } else {
        await play();
      }
      return;
    }
    _queue.setCurrentIndex(index);
    await _loadTrack(track, autoPlay: true);
  }

  Future<void> togglePlayPause() async {
    if (_playback.isPlaying || _playback.status == PlaybackStatus.buffering) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (_disposed) return;
    final track = _queue.currentTrack;
    if (track == null) return;
    if (_playback.status == PlaybackStatus.loading) return;
    final needsLoad = _playback.status == PlaybackStatus.error ||
        _playback.status == PlaybackStatus.stopped ||
        _playback.status == PlaybackStatus.idle ||
        _loadedTrackId != track.id;
    if (needsLoad) {
      await _loadTrack(track, autoPlay: true);
      return;
    }
    if (_playback.isPlaying) return;
    await _startPlayback();
  }

  Future<void> pause() async {
    if (_disposed) return;
    if (_playback.status == PlaybackStatus.loading) return;
    _pausedByFocus = false;
    try {
      await _engine.enginePause();
    } catch (_) {
      // 暂停失败时保持现状，等待引擎状态流纠正。
    }
    if (_disposed) return;
    _playback.markPaused();
  }

  /// 下一曲：[userInitiated] 为 false 时表示自然播完触发的自动切歌
  /// （单曲循环停留当前曲目，顺序模式到末尾结束队列）。
  Future<void> next({bool userInitiated = true}) async {
    if (_disposed || !_queue.hasQueue) return;
    final currentIndex = _queue.currentIndex;
    final target = _queue.nextIndex(userInitiated: userInitiated);
    if (target == null) {
      if (!userInitiated) await _finishQueue();
      return;
    }
    if (target == currentIndex) {
      await _restartCurrent();
      return;
    }
    _queue.setCurrentIndex(target);
    await _loadTrack(_queue.items[target], autoPlay: true);
  }

  Future<void> previous() async {
    if (_disposed || !_queue.hasQueue) return;
    final currentTrack = _queue.currentTrack;
    final currentLoaded = currentTrack != null && _loadedTrackId == currentTrack.id;
    if (currentLoaded && _playback.position > previousRestartThreshold) {
      await seek(Duration.zero);
      return;
    }
    final target = _queue.previousIndex();
    if (target == null) {
      if (currentLoaded) await seek(Duration.zero);
      return;
    }
    _queue.setCurrentIndex(target);
    await _loadTrack(_queue.items[target], autoPlay: true);
  }

  Future<void> seek(Duration position) async {
    if (_disposed || !_playback.hasTrack) return;
    var clamped = position;
    if (clamped < Duration.zero) clamped = Duration.zero;
    final duration = _playback.duration;
    if (duration > Duration.zero && clamped > duration) clamped = duration;
    _playback.seekOptimistic(clamped);
    try {
      await _engine.engineSeek(clamped);
    } catch (_) {
      // seek 失败时由引擎进度流回正。
    }
  }

  Future<void> setMode(PlayMode mode) async {
    if (_disposed) return;
    _queue.setMode(mode);
  }

  /// 追加到队列末尾且不打断当前播放；队列原本为空时装载首曲目（暂停态）。
  Future<void> appendToQueue(List<Track> tracks) async {
    if (_disposed || tracks.isEmpty) return;
    final wasEmpty = _queue.items.isEmpty;
    _queue.appendTracks(tracks);
    if (wasEmpty) {
      await _loadCurrent(autoPlay: false);
    }
  }

  /// 移除队列项：移除当前曲目时切到相邻曲目，队列清空时停止。
  Future<void> removeFromQueue(int index) async {
    if (_disposed || index < 0 || index >= _queue.items.length) return;
    final wasCurrent = index == _queue.currentIndex;
    final wasActive = _playback.isPlaying || _playback.status == PlaybackStatus.buffering;
    _queue.removeAt(index);
    if (_queue.items.isEmpty) {
      await stop();
      return;
    }
    if (wasCurrent) {
      _loadedTrackId = null;
      await _loadCurrent(autoPlay: wasActive);
    }
  }

  /// 清空队列并停止播放。
  Future<void> clearQueue() async {
    if (_disposed) return;
    await stop();
    _queue.clear();
  }

  Future<void> stop() async {
    if (_disposed) return;
    _requestSeq++;
    _lyricSeq++;
    _loadedTrackId = null;
    _pausedByFocus = false;
    try {
      await _engine.engineStop();
    } catch (_) {
      // 忽略停止异常。
    }
    if (_disposed) return;
    _engine.engineUpdateNowPlaying(null);
    _playback.reset();
  }

  // ---- 内部：装载与播放 ----

  Future<void> _loadCurrent({required bool autoPlay}) async {
    final track = _queue.currentTrack;
    if (track == null) return;
    await _loadTrack(track, autoPlay: autoPlay);
  }

  Future<void> _loadTrack(Track track, {required bool autoPlay}) async {
    final seq = ++_requestSeq;
    final lyricSeq = ++_lyricSeq;
    _pausedByFocus = false;
    _playback.beginLoad(track);
    _engine.engineUpdateNowPlaying(NowPlayingInfo.fromTrack(track));
    _syncEngineQueue();
    onTrackStarted?.call(track);
    unawaited(_loadLyrics(track, lyricSeq));

    final ResolvedSource source;
    try {
      source = await _sourceResolver.resolve(track);
    } catch (error) {
      if (seq != _requestSeq || _disposed) return;
      _failTrack(error);
      return;
    }
    if (seq != _requestSeq || _disposed) return;

    try {
      final duration = await _engine.engineLoad(source.uri);
      if (seq != _requestSeq || _disposed) return;
      _loadedTrackId = track.id;
      _playback.onEngineLoaded(duration: duration);
      if (autoPlay) {
        await _startPlayback();
      } else {
        _playback.markPaused();
      }
    } catch (error) {
      if (seq != _requestSeq || _disposed) return;
      _loadedTrackId = null;
      _failTrack(error);
    }
  }

  Future<void> _startPlayback() async {
    _pausedByFocus = false;
    try {
      await _engine.enginePlay();
    } catch (error) {
      if (_disposed) return;
      _playback.setError(ErrorMapper.messageOf(error));
    }
  }

  void _failTrack(Object error) {
    _loadedTrackId = null;
    final appError = ErrorMapper.fromError(error);
    _playback.setError(appError.message);
  }

  Future<void> _restartCurrent() async {
    if (_disposed || !_playback.hasTrack) return;
    _playback.seekOptimistic(Duration.zero);
    try {
      await _engine.engineSeek(Duration.zero);
    } catch (_) {
      // 忽略 seek 异常，继续尝试播放。
    }
    await _startPlayback();
  }

  /// 顺序播放到队尾：停在末尾（状态记为 stopped，再次播放会从头开始）。
  Future<void> _finishQueue() async {
    if (_disposed) return;
    _requestSeq++;
    _loadedTrackId = null;
    _pausedByFocus = false;
    _playback.markCompleted();
    try {
      await _engine.engineStop();
    } catch (_) {
      // 忽略停止异常。
    }
  }

  // ---- 引擎事件 ----

  void _onEngineState(EngineState state) {
    if (_disposed) return;
    switch (state.phase) {
      case EnginePhase.idle:
      case EnginePhase.loading:
        break;
      case EnginePhase.buffering:
        if (_playback.hasTrack) _playback.markBuffering();
      case EnginePhase.ready:
        if (!_playback.hasTrack) break;
        if (state.playing) {
          _playback.markPlaying();
        } else if (_playback.status != PlaybackStatus.loading) {
          _playback.markPaused();
        }
      case EnginePhase.completed:
        if (_handlingCompletion) break;
        _handlingCompletion = true;
        unawaited(() async {
          try {
            await next(userInitiated: false);
          } finally {
            _handlingCompletion = false;
          }
        }());
    }
  }

  void _onPosition(Duration position) {
    if (_disposed) return;
    _playback.onPosition(position);
  }

  void _onDuration(Duration? duration) {
    if (_disposed) return;
    _playback.onDuration(duration);
  }

  void _onBuffered(Duration buffered) {
    if (_disposed) return;
    _playback.onBuffered(buffered);
  }

  void _onEngineError(String message) {
    if (_disposed) return;
    _loadedTrackId = null;
    _playback.setError('播放失败，请稍后重试');
  }

  // ---- 音频焦点 ----

  Future<void> _onFocusEvent(AudioFocusEvent event) async {
    if (_disposed) return;
    switch (event) {
      case AudioFocusEvent.duck:
        if (_playback.isPlaying) {
          _ducked = true;
          try {
            await _engine.engineSetVolume(_duckVolume);
          } catch (_) {}
        }
      case AudioFocusEvent.pause:
        if (_playback.isPlaying || _playback.status == PlaybackStatus.buffering) {
          _pausedByFocus = true;
          try {
            await _engine.enginePause();
          } catch (_) {}
          if (_disposed) return;
          _playback.markPaused();
        }
      case AudioFocusEvent.resume:
        if (_ducked) {
          _ducked = false;
          try {
            await _engine.engineSetVolume(1.0);
          } catch (_) {}
        }
        if (_pausedByFocus) {
          _pausedByFocus = false;
          if (!_disposed && _playback.status == PlaybackStatus.paused) {
            await _startPlayback();
          }
        }
      case AudioFocusEvent.noisy:
        if (_playback.isPlaying || _playback.status == PlaybackStatus.buffering) {
          await pause();
        }
    }
  }

  // ---- 歌词 ----

  Future<void> _loadLyrics(Track track, int lyricSeq) async {
    String? raw;
    String? error;
    try {
      if (track.isLocal) {
        raw = await _readSidecarLyric(track);
      } else {
        final fetcher = onlineLyricFetcher;
        if (fetcher != null) raw = await fetcher(track.id);
      }
    } catch (e) {
      final appError = ErrorMapper.fromError(e);
      error = appError.type == AppErrorType.network ? '网络不可用，暂时无法加载歌词' : appError.message;
    }
    if (lyricSeq != _lyricSeq || _disposed) return;
    if (error != null) {
      _playback.setLyrics(null, error: error);
      return;
    }
    final lyrics = raw == null ? null : Lyrics.parse(raw);
    _playback.setLyrics(lyrics != null && lyrics.isNotEmpty ? lyrics : null);
  }

  /// 本地曲目读取同目录同名 .lrc 文件（不支持内嵌歌词）。
  Future<String?> _readSidecarLyric(Track track) async {
    final path = track.filePath;
    if (path == null || path.isEmpty) return null;
    try {
      final dot = path.lastIndexOf('.');
      final separator = path.lastIndexOf(RegExp(r'[/\\]'));
      final base = dot > separator ? path.substring(0, dot) : path;
      final file = File('$base.lrc');
      if (await file.exists()) return await file.readAsString();
    } catch (_) {
      // 无权限或文件不可读时视为无歌词。
    }
    return null;
  }

  // ---- PlaybackDelegate（通知栏 / 锁屏 / 耳机按键） ----

  @override
  Future<void> onPlayRequested() => play();

  @override
  Future<void> onPauseRequested() => pause();

  @override
  Future<void> onSkipNextRequested() => next();

  @override
  Future<void> onSkipPreviousRequested() => previous();

  @override
  Future<void> onStopRequested() => stop();

  @override
  Future<void> onSeekRequested(Duration position) => seek(position);

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _requestSeq++;
    _lyricSeq++;
    _queue.removeListener(_onQueueChanged);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _focusSubscription?.cancel();
    _focusSubscription = null;
  }
}
