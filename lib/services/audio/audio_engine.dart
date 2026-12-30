import 'dart:async';

import '../../data/models/track.dart';

enum EnginePhase { idle, loading, buffering, ready, completed }

class EngineState {
  const EngineState({required this.playing, required this.phase});

  final bool playing;
  final EnginePhase phase;

  @override
  String toString() => 'EngineState(playing: $playing, phase: ${phase.name})';
}

/// 通知栏 / 锁屏 / 耳机按键触发的播控请求，由播放协调器统一处理。
abstract class PlaybackDelegate {
  Future<void> onPlayRequested();
  Future<void> onPauseRequested();
  Future<void> onSkipNextRequested();
  Future<void> onSkipPreviousRequested();
  Future<void> onStopRequested();
  Future<void> onSeekRequested(Duration position);
}

/// 推送至系统媒体通知（notification / 锁屏）的曲目信息。
class NowPlayingInfo {
  const NowPlayingInfo({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    this.coverUrl,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String? coverUrl;

  factory NowPlayingInfo.fromTrack(Track track) {
    return NowPlayingInfo(
      id: track.id,
      title: track.title,
      artist: track.displayArtist,
      album: track.displayAlbum,
      durationMs: track.durationMs,
      coverUrl: track.coverUrl,
    );
  }
}

/// 音频引擎抽象：隔离 just_audio / audio_service，便于单元测试注入假实现。
abstract class AudioEngine {
  Stream<EngineState> get stateStream;
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<Duration> get bufferedStream;
  Stream<String> get errorStream;

  Duration get currentPosition;
  bool get isPlaying;

  Future<Duration?> engineLoad(Uri uri);

  /// 触发播放后立即返回：底层 just_audio 的 play() 直到暂停或播完才完成，
  /// 因此不能等待其完成，播放结果统一由 [stateStream] / [errorStream] 通知。
  Future<void> enginePlay();
  Future<void> enginePause();
  Future<void> engineSeek(Duration position);
  Future<void> engineStop();
  Future<void> engineSetVolume(double volume);
  Future<void> engineSetLoopOne(bool enabled);

  void engineUpdateNowPlaying(NowPlayingInfo? info);
  void engineUpdateQueue(List<NowPlayingInfo> items, int currentIndex);
  void engineUpdateModes({required bool repeatOne, required bool shuffle});

  Future<void> dispose();
}
