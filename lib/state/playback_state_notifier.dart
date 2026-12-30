import 'package:flutter/foundation.dart';

import '../data/models/lyrics.dart';
import '../data/models/track.dart';

enum PlaybackStatus {
  idle,
  loading,
  buffering,
  playing,
  paused,
  stopped,
  error;

  String get label {
    switch (this) {
      case PlaybackStatus.idle:
        return '未播放';
      case PlaybackStatus.loading:
        return '加载中';
      case PlaybackStatus.buffering:
        return '缓冲中';
      case PlaybackStatus.playing:
        return '播放中';
      case PlaybackStatus.paused:
        return '已暂停';
      case PlaybackStatus.stopped:
        return '已停止';
      case PlaybackStatus.error:
        return '播放失败';
    }
  }
}

/// 状态层 ChangeNotifier 之二：播放状态（状态、进度、时长、当前曲目与歌词）。
class PlaybackStateNotifier extends ChangeNotifier {
  Track? _currentTrack;
  PlaybackStatus _status = PlaybackStatus.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffered = Duration.zero;
  String? _errorMessage;
  Lyrics? _lyrics;
  bool _lyricsLoading = false;
  String? _lyricsError;

  Track? get currentTrack => _currentTrack;
  PlaybackStatus get status => _status;
  Duration get position => _position;
  Duration get duration => _duration;
  Duration get buffered => _buffered;
  String? get errorMessage => _errorMessage;
  Lyrics? get lyrics => _lyrics;
  bool get lyricsLoading => _lyricsLoading;
  String? get lyricsError => _lyricsError;

  bool get hasTrack => _currentTrack != null;
  bool get isPlaying => _status == PlaybackStatus.playing;
  bool get isActive =>
      _status == PlaybackStatus.playing ||
      _status == PlaybackStatus.buffering ||
      _status == PlaybackStatus.loading;

  /// 开始装载新曲目：立即切换展示的当前曲目，清空旧进度与旧歌词（避免歌词错位）。
  void beginLoad(Track track) {
    _currentTrack = track;
    _status = PlaybackStatus.loading;
    _position = Duration.zero;
    _duration = Duration(milliseconds: track.durationMs > 0 ? track.durationMs : 0);
    _buffered = Duration.zero;
    _errorMessage = null;
    _lyrics = null;
    _lyricsLoading = true;
    _lyricsError = null;
    notifyListeners();
  }

  /// 音频装载完成（装载顺序约束：媒体会话就绪后才发布时长）。
  void onEngineLoaded({Duration? duration}) {
    if (duration != null && duration > Duration.zero) {
      _duration = duration;
    }
    _position = Duration.zero;
    notifyListeners();
  }

  void markPlaying() {
    if (_currentTrack == null || _status == PlaybackStatus.playing) return;
    _status = PlaybackStatus.playing;
    _errorMessage = null;
    notifyListeners();
  }

  void markPaused() {
    if (_currentTrack == null) return;
    if (_status == PlaybackStatus.paused || _status == PlaybackStatus.stopped) return;
    _status = PlaybackStatus.paused;
    notifyListeners();
  }

  void markBuffering() {
    if (_currentTrack == null || _status == PlaybackStatus.buffering) return;
    _status = PlaybackStatus.buffering;
    notifyListeners();
  }

  void markStopped() {
    if (_status == PlaybackStatus.stopped && _position == Duration.zero) return;
    _status = PlaybackStatus.stopped;
    _position = Duration.zero;
    _buffered = Duration.zero;
    notifyListeners();
  }

  /// 自然播完且队列无法继续时的终态（展示为停止，重播时从 0 开始）。
  void markCompleted() {
    _status = PlaybackStatus.stopped;
    _position = _duration;
    notifyListeners();
  }

  void onPosition(Duration position) {
    if (_currentTrack == null) return;
    if (_status == PlaybackStatus.loading ||
        _status == PlaybackStatus.idle ||
        _status == PlaybackStatus.stopped) {
      return;
    }
    if (position == _position) return;
    _position = position;
    notifyListeners();
  }

  /// 清空状态（队列被清空 / 停止播放时）。
  void reset() {
    _currentTrack = null;
    _status = PlaybackStatus.idle;
    _position = Duration.zero;
    _duration = Duration.zero;
    _buffered = Duration.zero;
    _errorMessage = null;
    _lyrics = null;
    _lyricsLoading = false;
    _lyricsError = null;
    notifyListeners();
  }

  /// 乐观更新进度（seek 后立即反馈，随后由引擎进度流校准）。
  void seekOptimistic(Duration position) {
    if (_currentTrack == null) return;
    final clamped = position < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && position > _duration ? _duration : position);
    _position = clamped;
    notifyListeners();
  }

  void onDuration(Duration? duration) {
    if (duration == null || duration <= Duration.zero) return;
    if (duration == _duration) return;
    _duration = duration;
    notifyListeners();
  }

  void onBuffered(Duration buffered) {
    if (buffered == _buffered) return;
    _buffered = buffered;
    notifyListeners();
  }

  void setError(String message) {
    _status = PlaybackStatus.error;
    _errorMessage = message;
    notifyListeners();
  }

  void setLyricsLoading() {
    _lyricsLoading = true;
    _lyrics = null;
    _lyricsError = null;
    notifyListeners();
  }

  void setLyrics(Lyrics? lyrics, {String? error}) {
    _lyrics = lyrics;
    _lyricsLoading = false;
    _lyricsError = error;
    notifyListeners();
  }
}
