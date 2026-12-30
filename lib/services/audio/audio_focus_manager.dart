import 'dart:async';

import 'package:audio_session/audio_session.dart';

enum AudioFocusEvent {
  /// 短暂被压低音量（如导航播报）。
  duck,

  /// 被其他音频抢占，需要暂停。
  pause,

  /// 打断结束：恢复音量，并在因焦点暂停时恢复播放。
  resume,

  /// 耳机拔出等音频输出断开。
  noisy,
}

/// 音频焦点与耳机拔出事件的抽象，便于单元测试注入假实现。
abstract class AudioFocusManager {
  Future<void> configure();
  Stream<AudioFocusEvent> get events;
  Future<void> dispose();
}

/// 基于 audio_session 的系统实现（Android 音频焦点 + becoming noisy 广播）。
class SystemAudioFocusManager implements AudioFocusManager {
  final StreamController<AudioFocusEvent> _controller =
      StreamController<AudioFocusEvent>.broadcast();
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _noisySub;

  @override
  Stream<AudioFocusEvent> get events => _controller.stream;

  @override
  Future<void> configure() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _interruptionSub = session.interruptionEventStream.listen(_onInterruption);
    _noisySub = session.becomingNoisyEventStream.listen((_) {
      _emit(AudioFocusEvent.noisy);
    });
  }

  void _onInterruption(AudioInterruptionEvent event) {
    if (!event.begin) {
      _emit(AudioFocusEvent.resume);
      return;
    }
    switch (event.type) {
      case AudioInterruptionType.duck:
        _emit(AudioFocusEvent.duck);
      case AudioInterruptionType.pause:
      case AudioInterruptionType.unknown:
        _emit(AudioFocusEvent.pause);
    }
  }

  void _emit(AudioFocusEvent event) {
    if (!_controller.isClosed) _controller.add(event);
  }

  @override
  Future<void> dispose() async {
    await _interruptionSub?.cancel();
    await _noisySub?.cancel();
    _interruptionSub = null;
    _noisySub = null;
    await _controller.close();
  }
}
