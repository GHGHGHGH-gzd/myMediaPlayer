import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:museplay/state/play_queue_notifier.dart';

import 'fakes.dart';

void main() {
  group('队列基础操作', () {
    late FakeKeyValueStorage storage;
    late PlayQueueNotifier queue;

    setUp(() {
      storage = FakeKeyValueStorage();
      queue = PlayQueueNotifier(storage: storage);
    });

    test('replaceQueue 设置曲目与当前下标并处理越界', () {
      final tracks = [onlineTrack('a'), onlineTrack('b'), onlineTrack('c')];
      queue.replaceQueue(tracks, startIndex: 1);
      expect(queue.items.length, 3);
      expect(queue.currentIndex, 1);
      expect(queue.currentTrack?.id, 'b');
      expect(queue.hasQueue, isTrue);

      queue.replaceQueue(tracks, startIndex: 99);
      expect(queue.currentIndex, 0);

      queue.replaceQueue(tracks, startIndex: -5);
      expect(queue.currentIndex, 0);

      queue.replaceQueue(const []);
      expect(queue.currentIndex, -1);
      expect(queue.currentTrack, isNull);
      expect(queue.hasQueue, isFalse);
    });

    test('setCurrentIndex 校验范围并忽略重复设置', () {
      queue.replaceQueue([onlineTrack('a'), onlineTrack('b')]);
      var notifications = 0;
      queue.addListener(() => notifications++);

      queue.setCurrentIndex(1);
      expect(queue.currentTrack?.id, 'b');
      expect(notifications, 1);

      queue.setCurrentIndex(1);
      queue.setCurrentIndex(-1);
      queue.setCurrentIndex(2);
      expect(queue.currentIndex, 1);
      expect(notifications, 1);
    });

    test('appendTracks 追加并保持当前曲目；空队列时选中首项', () {
      queue.appendTracks([onlineTrack('a'), onlineTrack('b')]);
      expect(queue.currentIndex, 0);
      expect(queue.currentTrack?.id, 'a');

      queue.setCurrentIndex(1);
      queue.appendTracks([onlineTrack('c')]);
      expect(queue.items.map((t) => t.id).toList(), ['a', 'b', 'c']);
      expect(queue.currentIndex, 1);
      expect(queue.currentTrack?.id, 'b');

      queue.appendTracks(const []);
      expect(queue.items.length, 3);
    });

    test('removeAt 覆盖当前项前/当前项/最后一项与非法下标', () {
      queue.replaceQueue([onlineTrack('a'), onlineTrack('b'), onlineTrack('c')], startIndex: 1);

      expect(queue.removeAt(-1), isFalse);
      expect(queue.removeAt(10), isFalse);

      // 移除当前项之前的曲目：当前下标前移，当前曲目不变。
      expect(queue.removeAt(0), isFalse);
      expect(queue.items.map((t) => t.id).toList(), ['b', 'c']);
      expect(queue.currentIndex, 0);
      expect(queue.currentTrack?.id, 'b');

      // 移除当前项：停留原下标（若越界则落到最后一项）。
      expect(queue.removeAt(0), isTrue);
      expect(queue.items.map((t) => t.id).toList(), ['c']);
      expect(queue.currentIndex, 0);
      expect(queue.currentTrack?.id, 'c');

      expect(queue.removeAt(0), isTrue);
      expect(queue.items, isEmpty);
      expect(queue.currentIndex, -1);
      expect(queue.currentTrack, isNull);
    });

    test('removeAt 移除末尾当前曲目时回退到前一项', () {
      queue.replaceQueue([onlineTrack('a'), onlineTrack('b')], startIndex: 1);
      expect(queue.removeAt(1), isTrue);
      expect(queue.items.map((t) => t.id).toList(), ['a']);
      expect(queue.currentIndex, 0);
      expect(queue.currentTrack?.id, 'a');
    });

    test('clear 清空队列', () {
      queue.replaceQueue([onlineTrack('a')]);
      queue.clear();
      expect(queue.items, isEmpty);
      expect(queue.currentIndex, -1);
      expect(queue.hasQueue, isFalse);
    });

    test('setMode 更新播放模式并通知', () {
      var notifications = 0;
      queue.addListener(() => notifications++);
      queue.setMode(PlayMode.shuffle);
      expect(queue.mode, PlayMode.shuffle);
      expect(notifications, 1);
      queue.setMode(PlayMode.shuffle);
      expect(notifications, 1);
    });
  });

  group('切歌下标计算', () {
    late PlayQueueNotifier queue;

    setUp(() {
      queue = PlayQueueNotifier(storage: FakeKeyValueStorage());
      queue.replaceQueue([onlineTrack('a'), onlineTrack('b'), onlineTrack('c')]);
    });

    test('顺序模式：到末尾返回 null', () {
      expect(queue.nextIndex(), 1);
      queue.setCurrentIndex(1);
      expect(queue.nextIndex(), 2);
      queue.setCurrentIndex(2);
      expect(queue.nextIndex(), isNull);
      expect(queue.previousIndex(), 1);
      queue.setCurrentIndex(0);
      expect(queue.previousIndex(), isNull);
    });

    test('单曲循环：自动切歌停留当前，手动切歌前进', () {
      queue.setMode(PlayMode.repeatOne);
      queue.setCurrentIndex(1);
      expect(queue.nextIndex(userInitiated: false), 1);
      expect(queue.nextIndex(userInitiated: true), 2);
      queue.setCurrentIndex(2);
      expect(queue.nextIndex(userInitiated: true), isNull);
    });

    test('随机模式：不连续重复当前曲目，单曲队列返回 0', () {
      queue.setMode(PlayMode.shuffle);
      queue.setCurrentIndex(1);
      final random = Random(7);
      for (var i = 0; i < 100; i++) {
        final next = queue.nextIndex(random: random)!;
        expect(next, inInclusiveRange(0, 2));
        expect(next, isNot(1));
      }
      queue.replaceQueue([onlineTrack('only')]);
      expect(queue.nextIndex(), 0);
    });

    test('空队列返回 null', () {
      queue.clear();
      expect(queue.nextIndex(), isNull);
      expect(queue.previousIndex(), isNull);
    });
  });

  group('持久化与恢复', () {
    test('队列变化写入快照并可冷启动恢复', () async {
      final storage = FakeKeyValueStorage();
      final queue = PlayQueueNotifier(storage: storage);
      queue.replaceQueue([onlineTrack('a'), onlineTrack('b'), onlineTrack('c')], startIndex: 1);
      queue.setMode(PlayMode.repeatOne);
      await flush();

      final restored = PlayQueueNotifier(storage: storage);
      await restored.restore();
      expect(restored.items.map((t) => t.id).toList(), ['a', 'b', 'c']);
      expect(restored.currentIndex, 1);
      expect(restored.currentTrack?.id, 'b');
      expect(restored.mode, PlayMode.repeatOne);
    });

    test('快照损坏或下标越界时安全兜底', () async {
      final storage = FakeKeyValueStorage();
      await storage.setString('queue_state', 'not-json');
      final corrupted = PlayQueueNotifier(storage: storage);
      await corrupted.restore();
      expect(corrupted.items, isEmpty);
      expect(corrupted.currentIndex, -1);

      await storage.setJson('queue_state', {
        'items': [onlineTrack('a').toJson()],
        'index': 99,
        'mode': 'unknown-mode',
      });
      final outOfRange = PlayQueueNotifier(storage: storage);
      await outOfRange.restore();
      expect(outOfRange.items.length, 1);
      expect(outOfRange.currentIndex, 0);
      expect(outOfRange.mode, PlayMode.order);
    });

    test('空存储恢复保持初始状态', () async {
      final queue = PlayQueueNotifier(storage: FakeKeyValueStorage());
      await queue.restore();
      expect(queue.items, isEmpty);
      expect(queue.currentIndex, -1);
      expect(queue.mode, PlayMode.order);
    });
  });
}
