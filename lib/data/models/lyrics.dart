class LrcLine {
  const LrcLine({required this.time, required this.text});

  final Duration time;
  final String text;

  @override
  bool operator ==(Object other) => other is LrcLine && other.time == time && other.text == text;

  @override
  int get hashCode => Object.hash(time, text);
}

/// LRC 歌词模型：负责解析与按播放进度定位当前行（FR-09）。
class Lyrics {
  const Lyrics(this.lines);

  final List<LrcLine> lines;

  bool get isEmpty => lines.isEmpty;
  bool get isNotEmpty => lines.isNotEmpty;

  static final RegExp _timeTag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
  static final RegExp _offsetTag = RegExp(r'\[offset:\s*([+-]?\d+)\s*\]', caseSensitive: false);

  /// 解析 LRC 文本；支持一行多时间标签与 [offset] 偏移，结果按时间升序。
  static Lyrics parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const Lyrics([]);

    var offsetMs = 0;
    final offsetMatch = _offsetTag.firstMatch(raw);
    if (offsetMatch != null) {
      offsetMs = int.tryParse(offsetMatch.group(1)!) ?? 0;
    }

    final entries = <LrcLine>[];
    for (final rawLine in raw.split(RegExp(r'\r\n|\r|\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final matches = _timeTag.allMatches(line).toList();
      if (matches.isEmpty) continue; // [ti:]/[ar:] 等元数据行
      final text = line.replaceAll(_timeTag, '').trim();
      for (final m in matches) {
        final minutes = int.parse(m.group(1)!);
        final seconds = int.parse(m.group(2)!);
        final fractionRaw = m.group(3);
        var fractionMs = 0;
        if (fractionRaw != null) {
          if (fractionRaw.length == 3) {
            fractionMs = int.parse(fractionRaw);
          } else if (fractionRaw.length == 2) {
            fractionMs = int.parse(fractionRaw) * 10;
          } else {
            fractionMs = int.parse(fractionRaw) * 100;
          }
        }
        var timeMs = minutes * 60 * 1000 + seconds * 1000 + fractionMs + offsetMs;
        if (timeMs < 0) timeMs = 0;
        entries.add(LrcLine(time: Duration(milliseconds: timeMs), text: text));
      }
    }
    entries.sort((a, b) => a.time.compareTo(b.time));
    return Lyrics(List.unmodifiable(entries));
  }

  /// 返回 [position] 对应的歌词行下标；尚未到达首行时返回 -1。
  int lineIndexAt(Duration position) {
    if (lines.isEmpty) return -1;
    if (position < lines.first.time) return -1;
    var low = 0;
    var high = lines.length - 1;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (lines[mid].time <= position) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }
}
