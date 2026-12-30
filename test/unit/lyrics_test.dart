import 'package:flutter_test/flutter_test.dart';
import 'package:museplay/data/models/lyrics.dart';

void main() {
  group('Lyrics.parse', () {
    test('空文本与 null 返回空歌词', () {
      expect(Lyrics.parse(null).isEmpty, isTrue);
      expect(Lyrics.parse('').isEmpty, isTrue);
      expect(Lyrics.parse('   \n  ').isEmpty, isTrue);
    });

    test('忽略元数据行并解析时间标签', () {
      const raw = '''
[ti:测试歌曲]
[ar:测试歌手]
[00:01.50]第一行
[01:02.345]第二行
[02:03.5]第三行
''';
      final lyrics = Lyrics.parse(raw);
      expect(lyrics.lines.length, 3);
      expect(lyrics.lines[0], const LrcLine(time: Duration(milliseconds: 1500), text: '第一行'));
      expect(lyrics.lines[1], const LrcLine(time: Duration(milliseconds: 62345), text: '第二行'));
      expect(lyrics.lines[2], const LrcLine(time: Duration(milliseconds: 123500), text: '第三行'));
    });

    test('支持一行多时间标签并升序排序', () {
      const raw = '[00:20.00][00:10.00]副歌\n[00:30.00]尾声';
      final lyrics = Lyrics.parse(raw);
      expect(lyrics.lines.map((l) => l.text).toList(), ['副歌', '副歌', '尾声']);
      expect(lyrics.lines.map((l) => l.time.inSeconds).toList(), [10, 20, 30]);
    });

    test('支持 [offset] 偏移并在负值时归零', () {
      const raw = '[offset:500]\n[00:01.00]正偏移\n[offset:-2000]\n[00:01.00]负偏移';
      final positive = Lyrics.parse('[offset:500]\n[00:01.00]正偏移');
      expect(positive.lines.single.time, const Duration(milliseconds: 1500));

      final negative = Lyrics.parse('[offset:-2000]\n[00:01.00]负偏移');
      expect(negative.lines.single.time, Duration.zero);
      expect(raw, isNotEmpty);
    });

    test('兼容 . 与 : 毫秒分隔符', () {
      final lyrics = Lyrics.parse('[00:05:250]冒号分隔\n[00:06.25]两位小数');
      expect(lyrics.lines[0].time, const Duration(milliseconds: 5250));
      expect(lyrics.lines[1].time, const Duration(milliseconds: 6250));
    });
  });

  group('Lyrics.lineIndexAt', () {
    final lyrics = Lyrics.parse('[00:01.00]a\n[00:03.00]b\n[00:05.00]c');

    test('空歌词始终返回 -1', () {
      expect(const Lyrics([]).lineIndexAt(const Duration(seconds: 10)), -1);
    });

    test('首行之前返回 -1', () {
      expect(lyrics.lineIndexAt(Duration.zero), -1);
      expect(lyrics.lineIndexAt(const Duration(milliseconds: 999)), -1);
    });

    test('命中行边界与区间', () {
      expect(lyrics.lineIndexAt(const Duration(milliseconds: 1000)), 0);
      expect(lyrics.lineIndexAt(const Duration(milliseconds: 2999)), 0);
      expect(lyrics.lineIndexAt(const Duration(milliseconds: 3000)), 1);
      expect(lyrics.lineIndexAt(const Duration(milliseconds: 4999)), 1);
      expect(lyrics.lineIndexAt(const Duration(milliseconds: 5000)), 2);
      expect(lyrics.lineIndexAt(const Duration(minutes: 10)), 2);
    });
  });
}
