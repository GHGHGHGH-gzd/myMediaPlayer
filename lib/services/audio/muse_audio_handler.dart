import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import 'audio_engine.dart';

/// 真实音频引擎：just_audio 负责解码播放，audio_service 负责前台服务与媒体通知。
///
/// 音频焦点由 [PlaybackCoordinator] 通过 audio_session 统一处理（handleInterruptions: false），
/// 通知栏 / 锁屏 / 耳机按键的播控请求经 [delegate] 转交给协调器。
class MuseAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler
    implements AudioEngine {
  MuseAudioHandler({AudioPlayer? player})
      : _player = player ?? AudioPlayer(handleInterruptions: false) {
    _subscriptions.add(_player.playerStateStream.listen(_onPlayerState));
    _subscriptions.add(_player.errorStream.listen(_onPlayerError));
  }

  final AudioPlayer _player;
  final StreamController<EngineState> _stateController =
      StreamController<EngineState>.broadcast();
  final StreamController<String> _errorController = StreamController<String>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  PlaybackDelegate? delegate;

  AudioProcessingState _processingState = AudioProcessingState.idle;
  bool _playing = false;
  int? _errorCode;
  String? _errorMessage;
  AudioServiceRepeatMode _repeatMode = AudioServiceRepeatMode.none;
  AudioServiceShuffleMode _shuffleMode = AudioServiceShuffleMode.none;
  int? _queueIndex;

  // ---- AudioEngine streams ----

  @override
  Stream<EngineState> get stateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<Duration> get bufferedStream => _player.bufferedPositionStream;

  @override
  Stream<String> get errorStream => _errorController.stream;

  @override
  Duration get currentPosition => _player.position;

  @override
  bool get isPlaying => _player.playing;

  // ---- AudioEngine controls ----

  @override
  Future<Duration?> engineLoad(Uri uri) {
    return _player.setAudioSource(AudioSource.uri(uri));
  }

  @override
  Future<void> enginePlay() async {
    // just_audio 的 play() 直到暂停 / 播完才完成，这里只负责触发。
    unawaited(_player.play().catchError((Object _) {}));
  }

  @override
  Future<void> enginePause() => _player.pause();

  @override
  Future<void> engineSeek(Duration position) => _player.seek(position);

  @override
  Future<void> engineStop() => _player.stop();

  @override
  Future<void> engineSetVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> engineSetLoopOne(bool enabled) {
    return _player.setLoopMode(enabled ? LoopMode.one : LoopMode.off);
  }

  // ---- 系统媒体通知信息 ----

  @override
  void engineUpdateNowPlaying(NowPlayingInfo? info) {
    if (info == null) {
      mediaItem.add(null);
      return;
    }
    mediaItem.add(_toMediaItem(info));
  }

  @override
  void engineUpdateQueue(List<NowPlayingInfo> items, int currentIndex) {
    _queueIndex = currentIndex >= 0 && currentIndex < items.length ? currentIndex : null;
    queue.add([for (final item in items) _toMediaItem(item)]);
    _pushPlaybackState();
  }

  @override
  void engineUpdateModes({required bool repeatOne, required bool shuffle}) {
    _repeatMode = repeatOne ? AudioServiceRepeatMode.one : AudioServiceRepeatMode.none;
    _shuffleMode = shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none;
    _pushPlaybackState();
  }

  MediaItem _toMediaItem(NowPlayingInfo info) {
    return MediaItem(
      id: info.id,
      title: info.title.isEmpty ? '未知曲目' : info.title,
      artist: info.artist,
      album: info.album,
      duration: info.durationMs > 0 ? Duration(milliseconds: info.durationMs) : null,
      artUri: info.coverUrl == null ? null : Uri.tryParse(info.coverUrl!),
    );
  }

  // ---- 通知栏 / 锁屏 / 耳机按键 ----

  @override
  Future<void> play() async {
    await delegate?.onPlayRequested();
  }

  @override
  Future<void> pause() async {
    await delegate?.onPauseRequested();
  }

  @override
  Future<void> skipToNext() async {
    await delegate?.onSkipNextRequested();
  }

  @override
  Future<void> skipToPrevious() async {
    await delegate?.onSkipPreviousRequested();
  }

  @override
  Future<void> stop() async {
    await delegate?.onStopRequested();
  }

  @override
  Future<void> seek(Duration position) async {
    await delegate?.onSeekRequested(position);
  }

  // ---- 引擎事件 -> 通知状态 ----

  void _onPlayerState(PlayerState state) {
    _processingState = _mapProcessingState(state.processingState);
    _playing = state.playing;
    _errorCode = null;
    _errorMessage = null;
    if (!_stateController.isClosed) {
      _stateController.add(EngineState(
        playing: state.playing,
        phase: _mapPhase(state.processingState),
      ));
    }
    _pushPlaybackState();
  }

  void _onPlayerError(PlayerException error) {
    final message = error.message?.trim();
    final text = (message == null || message.isEmpty) ? '播放器发生未知错误' : message;
    _errorCode = error.code;
    _errorMessage = text;
    if (!_stateController.isClosed) {
      _stateController.add(const EngineState(playing: false, phase: EnginePhase.idle));
    }
    if (!_errorController.isClosed) _errorController.add(text);
    _pushPlaybackState();
  }

  void _pushPlaybackState() {
    playbackState.add(PlaybackState(
      processingState: _processingState,
      playing: _playing,
      controls: [
        MediaControl.skipToPrevious,
        _playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
      ],
      androidCompactActionIndices: const [0, 1, 2],
      systemActions: const {MediaAction.seek},
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: 1.0,
      queueIndex: _queueIndex,
      repeatMode: _repeatMode,
      shuffleMode: _shuffleMode,
      errorCode: _errorCode,
      errorMessage: _errorMessage,
    ));
  }

  static EnginePhase _mapPhase(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return EnginePhase.idle;
      case ProcessingState.loading:
        return EnginePhase.loading;
      case ProcessingState.buffering:
        return EnginePhase.buffering;
      case ProcessingState.ready:
        return EnginePhase.ready;
      case ProcessingState.completed:
        return EnginePhase.completed;
    }
  }

  static AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  @override
  Future<void> dispose() async {
    delegate = null;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _player.dispose();
    await _stateController.close();
    await _errorController.close();
  }
}
