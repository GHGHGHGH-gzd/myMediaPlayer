import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart' hide EnginePhase;
import 'package:museplay/core/errors.dart';
import 'package:museplay/services/audio/audio_engine.dart';
import 'package:museplay/services/audio/audio_focus_manager.dart';
import 'package:museplay/services/audio/playback_coordinator.dart';
import 'package:museplay/services/audio/source_resolver.dart';
import 'package:museplay/state/play_queue_notifier.dart';
import 'package:museplay/state/playback_state_notifier.dart';

import 'fakes.dart';

class _Harness {
  _Harness({LyricFetcher? lyricFetcher}) {
    coordinator = PlaybackCoordinator(
      engine: engine,
      queue: queue,
      playback: playback,
      sourceResolver: resolver,
      focusManager: focusManager,
      onlineLyricFetcher: lyricFetcher,
    );
    coordinator.start();
  }

  final FakeAudioEngine engine = FakeAudioEngine();
  final PlayQueueNotifier queue = PlayQueueNotifier(storage: FakeKeyValueStorage());
  final PlaybackStateNotifier playback = PlaybackStateNotifier();
  final FakeSourceResolver resolver = FakeSourceResolver();
  final FakeAudioFocusManager focusManager = FakeAudioFocusManager();
  late final PlaybackCoordinator coordinator;

  Future<void> dispose() async {
    await coordinator.dispose();
    await engine.dispose();
    await focusManager.dispose();
  }
}

void main() {
  group('装载与播放', () {
    test('playTracks 装载音源、更新队列与播放状态', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final a = onlineTrack('a');
      final b = onlineTrack('b');

      await h.coordinator.playTracks([a, b], startIndex: 1);
      await flush();

      expect(h.queue.items.map((t) => t.id).toList(), ['a', 'b']);
      expect(h.queue.currentIndex, 1);
      expect(h.playback.currentTrack?.id, 'b');
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.coordinator.loadedTrackId, 'b');
      expect(h.playback.duration, const Duration(minutes: 3));
      expect(h.engine.loadedUris.map((u) => u.toString()).toList(), ['https://cdn.test/b.mp3']);
      expect(h.engine.playCount, 1);
      expect(h.engine.nowPlaying.last?.id, 'b');
      expect(h.engine.queues.last.map((i) => i.id).toList(), ['a', 'b']);
      expect(h.engine.lastQueueIndex, 1);
      expect(h.focusManager.configureCount, 1);
    });

    test('装载中重复调用 play 不会重复解析与装载', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final a = onlineTrack('a');
      final hold = h.resolver.hold('a');

      final pending = h.coordinator.playTracks([a]);
      await flush();
      expect(h.playback.status, PlaybackStatus.loading);

      await h.coordinator.play();
      expect(h.resolver.resolveCount, 1);

      hold.complete(ResolvedSource(uri: Uri.parse('https://cdn.test/a.mp3')));
      await pending;
      await flush();
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.playCount, 1);
    });

    test('源解析失败进入错误态，重试后恢复播放', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.resolver.nextError = AppError.network();

      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();
      expect(h.playback.status, PlaybackStatus.error);
      expect(h.playback.errorMessage, '网络连接失败，请检查网络后重试');
      expect(h.coordinator.loadedTrackId, isNull);

      await h.coordinator.play();
      await flush();
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.playback.errorMessage, isNull);
      expect(h.engine.playCount, 1);
    });

    test('引擎错误事件进入错误态', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      h.engine.emitError('decoder failed');
      await flush();
      expect(h.playback.status, PlaybackStatus.error);
      expect(h.playback.errorMessage, '播放失败，请稍后重试');
      expect(h.coordinator.loadedTrackId, isNull);
    });

    test('引擎位置 / 缓冲 / 时长事件同步到播放状态', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      h.engine.emitPosition(const Duration(seconds: 12));
      h.engine.emitBuffered(const Duration(seconds: 30));
      h.engine.emitDuration(const Duration(minutes: 4));
      await flush();

      expect(h.playback.position, const Duration(seconds: 12));
      expect(h.playback.buffered, const Duration(seconds: 30));
      expect(h.playback.duration, const Duration(minutes: 4));
    });
  });

  group('切歌竞态（FR-07）', () {
    test('慢解析结果在切歌后被丢弃，不覆盖新曲目', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final holdA = h.resolver.hold('a');

      final pendingA = h.coordinator.playTracks([onlineTrack('a')]);
      await flush();
      expect(h.playback.currentTrack?.id, 'a');
      expect(h.playback.status, PlaybackStatus.loading);

      await h.coordinator.playTracks([onlineTrack('b')]);
      await flush();
      expect(h.playback.currentTrack?.id, 'b');
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.coordinator.loadedTrackId, 'b');

      holdA.complete(ResolvedSource(uri: Uri.parse('https://cdn.test/a.mp3')));
      await pendingA;
      await flush();

      expect(h.playback.currentTrack?.id, 'b');
      expect(h.coordinator.loadedTrackId, 'b');
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.loadedUris.map((u) => u.toString()).toList(), ['https://cdn.test/b.mp3']);
    });

    test('慢引擎装载结果过期后丢弃，不覆盖新曲目状态', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final loadA = Completer<Duration?>();
      h.engine.loadHolders['https://cdn.test/a.mp3'] = loadA;
      h.engine.durationsByUri['https://cdn.test/b.mp3'] = const Duration(seconds: 222);

      final pendingA = h.coordinator.playTracks([onlineTrack('a')]);
      await flush();
      expect(h.playback.status, PlaybackStatus.loading);

      await h.coordinator.playTracks([onlineTrack('b')]);
      await flush();
      expect(h.coordinator.loadedTrackId, 'b');
      expect(h.playback.duration, const Duration(seconds: 222));
      expect(h.playback.status, PlaybackStatus.playing);

      loadA.complete(const Duration(seconds: 999));
      await pendingA;
      await flush();

      expect(h.coordinator.loadedTrackId, 'b');
      expect(h.playback.currentTrack?.id, 'b');
      expect(h.playback.duration, const Duration(seconds: 222));
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.playCount, 1);
    });

    test('stop 后在途解析结果被丢弃', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final hold = h.resolver.hold('a');
      final pending = h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      await h.coordinator.stop();
      await flush();
      expect(h.playback.status, PlaybackStatus.idle);
      expect(h.playback.currentTrack, isNull);

      hold.complete(ResolvedSource(uri: Uri.parse('https://cdn.test/a.mp3')));
      await pending;
      await flush();
      expect(h.playback.status, PlaybackStatus.idle);
      expect(h.playback.currentTrack, isNull);
      expect(h.coordinator.loadedTrackId, isNull);
      expect(h.engine.playCount, 0);
    });
  });

  group('歌词加载（FR-09）', () {
    test('旧曲目的慢歌词请求不覆盖新曲目歌词', () async {
      final requests = <String, Completer<String?>>{};
      final h = _Harness(lyricFetcher: (trackId) {
        final completer = Completer<String?>();
        requests[trackId] = completer;
        return completer.future;
      });
      addTearDown(h.dispose);

      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();
      expect(requests['a'], isNotNull);
      expect(h.playback.lyricsLoading, isTrue);
      expect(h.playback.lyrics, isNull);

      await h.coordinator.playTracks([onlineTrack('b')]);
      await flush();
      expect(requests['b'], isNotNull);
      expect(h.playback.currentTrack?.id, 'b');

      requests['b']!.complete('[00:01.00]B 的歌词');
      await flush();
      expect(h.playback.lyricsLoading, isFalse);
      expect(h.playback.lyrics?.lines.single.text, 'B 的歌词');

      requests['a']!.complete('[00:01.00]A 的歌词');
      await flush();
      expect(h.playback.lyrics?.lines.single.text, 'B 的歌词');
      expect(h.playback.lyricsLoading, isFalse);
    });

    test('在线歌词请求失败展示友好文案', () async {
      final h = _Harness(lyricFetcher: (trackId) async => throw AppError.network());
      addTearDown(h.dispose);

      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      expect(h.playback.lyrics, isNull);
      expect(h.playback.lyricsLoading, isFalse);
      expect(h.playback.lyricsError, '网络不可用，暂时无法加载歌词');
    });

    test('本地曲目读取同目录同名 .lrc 歌词', () async {
      final dir = await Directory.systemTemp.createTemp('muse_lyric_test');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final mp3Path = '${dir.path}${Platform.pathSeparator}song.mp3';
      final lrc = File('${dir.path}${Platform.pathSeparator}song.lrc');
      await lrc.writeAsString('[00:02.00]本地歌词');

      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([localTrack('loc1', filePath: mp3Path)]);
      await waitUntil(() => !h.playback.lyricsLoading);
      await flush();

      expect(h.playback.lyrics?.lines.single.text, '本地歌词');
      expect(h.playback.lyricsLoading, isFalse);
      expect(h.playback.lyricsError, isNull);
    });
  });

  group('播完与切歌', () {
    test('自然播完按顺序自动播放下一首，队尾播完停在终态', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a'), onlineTrack('b')]);
      await flush();
      expect(h.playback.currentTrack?.id, 'a');

      h.engine.emitState(const EngineState(playing: false, phase: EnginePhase.completed));
      await flush(14);
      expect(h.queue.currentIndex, 1);
      expect(h.playback.currentTrack?.id, 'b');
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.loadedUris.length, 2);

      h.engine.emitState(const EngineState(playing: false, phase: EnginePhase.completed));
      await flush(14);
      expect(h.playback.status, PlaybackStatus.stopped);
      expect(h.playback.position, h.playback.duration);
      expect(h.coordinator.loadedTrackId, isNull);
      expect(h.engine.stopCount, 1);
    });

    test('单曲循环自动播完重播当前曲目而不重新装载', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.queue.setMode(PlayMode.repeatOne);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      h.engine.emitState(const EngineState(playing: false, phase: EnginePhase.completed));
      await flush(14);

      expect(h.playback.currentTrack?.id, 'a');
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.loadedUris.length, 1);
      expect(h.engine.seeks.last, Duration.zero);
      expect(h.engine.playCount, 2);
    });

    test('previous：播放超过阈值时回到曲首，否则切到上一曲', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a'), onlineTrack('b')], startIndex: 1);
      await flush();

      h.engine.emitPosition(const Duration(seconds: 5));
      await flush();
      await h.coordinator.previous();
      await flush();
      expect(h.queue.currentIndex, 1);
      expect(h.playback.currentTrack?.id, 'b');
      expect(h.engine.seeks.last, Duration.zero);
      expect(h.engine.loadedUris.length, 1);

      await h.coordinator.previous();
      await flush();
      expect(h.queue.currentIndex, 0);
      expect(h.playback.currentTrack?.id, 'a');
      expect(h.engine.loadedUris.length, 2);
      expect(h.playback.status, PlaybackStatus.playing);
    });

    test('next(userInitiated: true) 在顺序模式末尾不切歌', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      await h.coordinator.next();
      await flush();
      expect(h.playback.currentTrack?.id, 'a');
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.loadedUris.length, 1);
    });

    test('seek 对越界进度做钳制并同步引擎', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();
      expect(h.playback.duration, const Duration(minutes: 3));

      await h.coordinator.seek(const Duration(minutes: 10));
      expect(h.playback.position, const Duration(minutes: 3));
      expect(h.engine.seeks.last, const Duration(minutes: 3));

      await h.coordinator.seek(const Duration(seconds: -5));
      expect(h.playback.position, Duration.zero);
      expect(h.engine.seeks.last, Duration.zero);
    });
  });

  group('音频焦点（FR-13）', () {
    test('duck 压低音量，resume 恢复音量', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      h.focusManager.emit(AudioFocusEvent.duck);
      await flush();
      expect(h.engine.volumes.last, closeTo(0.3, 1e-9));
      expect(h.playback.status, PlaybackStatus.playing);

      h.focusManager.emit(AudioFocusEvent.resume);
      await flush();
      expect(h.engine.volumes.last, 1.0);
    });

    test('焦点抢占暂停后，焦点恢复时自动续播', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();
      expect(h.engine.playCount, 1);

      h.focusManager.emit(AudioFocusEvent.pause);
      await flush();
      expect(h.playback.status, PlaybackStatus.paused);
      expect(h.engine.pauseCount, 1);

      h.focusManager.emit(AudioFocusEvent.resume);
      await flush();
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.playCount, 2);
    });

    test('用户主动暂停后，焦点恢复不会打断用户意图', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      await h.coordinator.pause();
      await flush();
      expect(h.playback.status, PlaybackStatus.paused);
      final playsAfterUserPause = h.engine.playCount;

      h.focusManager.emit(AudioFocusEvent.pause);
      await flush();
      h.focusManager.emit(AudioFocusEvent.resume);
      await flush();

      expect(h.playback.status, PlaybackStatus.paused);
      expect(h.engine.playCount, playsAfterUserPause);
    });

    test('耳机拔出（noisy）时暂停播放', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      h.focusManager.emit(AudioFocusEvent.noisy);
      await flush();
      expect(h.playback.status, PlaybackStatus.paused);
      expect(h.engine.pauseCount, 1);
    });
  });

  group('队列操作', () {
    test('appendToQueue 到空队列时装载首曲目但不自动播放', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.appendToQueue([onlineTrack('a')]);
      await flush();

      expect(h.queue.items.map((t) => t.id).toList(), ['a']);
      expect(h.playback.currentTrack?.id, 'a');
      expect(h.playback.status, PlaybackStatus.paused);
      expect(h.engine.loadedUris.length, 1);
      expect(h.engine.playCount, 0);

      await h.coordinator.play();
      await flush();
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.playCount, 1);
    });

    test('appendToQueue 到非空队列不打断当前播放', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();

      await h.coordinator.appendToQueue([onlineTrack('b'), onlineTrack('c')]);
      await flush();

      expect(h.queue.items.map((t) => t.id).toList(), ['a', 'b', 'c']);
      expect(h.playback.currentTrack?.id, 'a');
      expect(h.playback.status, PlaybackStatus.playing);
      expect(h.engine.loadedUris.length, 1);
      expect(h.engine.queues.last.length, 3);
    });

    test('removeFromQueue 移除当前项切到相邻曲目，清空后停止', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a'), onlineTrack('b'), onlineTrack('c')]);
      await flush();

      await h.coordinator.removeFromQueue(0);
      await flush();
      expect(h.queue.items.map((t) => t.id).toList(), ['b', 'c']);
      expect(h.queue.currentIndex, 0);
      expect(h.playback.currentTrack?.id, 'b');
      expect(h.coordinator.loadedTrackId, 'b');
      expect(h.playback.status, PlaybackStatus.playing);

      await h.coordinator.removeFromQueue(1);
      await flush();
      expect(h.queue.items.map((t) => t.id).toList(), ['b']);
      expect(h.playback.currentTrack?.id, 'b');
      expect(h.coordinator.loadedTrackId, 'b');

      await h.coordinator.removeFromQueue(0);
      await flush();
      expect(h.queue.items, isEmpty);
      expect(h.playback.status, PlaybackStatus.idle);
      expect(h.playback.currentTrack, isNull);
      expect(h.engine.stopCount, 1);
    });

    test('clearQueue 停止播放并清空队列', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.playTracks([onlineTrack('a'), onlineTrack('b')]);
      await flush();

      await h.coordinator.clearQueue();
      await flush();
      expect(h.queue.items, isEmpty);
      expect(h.queue.currentIndex, -1);
      expect(h.playback.currentTrack, isNull);
      expect(h.playback.status, PlaybackStatus.idle);
      expect(h.engine.stopCount, 1);
      expect(h.engine.nowPlaying.last, isNull);
    });

    test('播放模式同步到引擎（单曲循环与随机）', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.coordinator.setMode(PlayMode.repeatOne);
      await flush();
      expect(h.engine.lastRepeatOne, isTrue);
      expect(h.engine.lastShuffle, isFalse);

      await h.coordinator.setMode(PlayMode.shuffle);
      await flush();
      expect(h.engine.lastRepeatOne, isFalse);
      expect(h.engine.lastShuffle, isTrue);
    });

    test('dispose 后停止响应引擎与焦点事件', () async {
      final h = _Harness();
      await h.coordinator.playTracks([onlineTrack('a')]);
      await flush();
      await h.coordinator.dispose();

      h.engine.emitError('late error');
      h.focusManager.emit(AudioFocusEvent.pause);
      await flush();
      expect(h.playback.status, PlaybackStatus.playing);
      await h.engine.dispose();
      await h.focusManager.dispose();
    });
  });
}
