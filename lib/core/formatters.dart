String formatDuration(Duration duration) {
  final negative = duration.isNegative;
  final totalSeconds = duration.inSeconds.abs();
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  final text = hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  return negative ? '-$text' : text;
}

String formatDurationMs(int? ms) {
  if (ms == null || ms <= 0) return '--:--';
  return formatDuration(Duration(milliseconds: ms));
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final text = unit == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(value >= 100 ? 0 : 1);
  return '$text ${units[unit]}';
}

String formatDateTime(int? millisecondsSinceEpoch) {
  if (millisecondsSinceEpoch == null || millisecondsSinceEpoch <= 0) return '--';
  final dt = DateTime.fromMillisecondsSinceEpoch(millisecondsSinceEpoch);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
}

/// 曲库分组索引字母：英文取首字母，其它（中文/数字/符号）归入 '#'。
String groupLetterOf(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '#';
  final first = trimmed[0].toUpperCase();
  if (first.codeUnitAt(0) >= 65 && first.codeUnitAt(0) <= 90) return first;
  return '#';
}
