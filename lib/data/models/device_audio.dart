/// 原生 MediaStore 查询返回的设备音频文件元数据。
class DeviceAudio {
  const DeviceAudio({
    required this.mediaId,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.filePath,
    required this.dateModified,
    required this.sizeBytes,
  });

  final int mediaId;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String filePath;
  final int dateModified;
  final int sizeBytes;

  factory DeviceAudio.fromMap(Map<Object?, Object?> map) {
    return DeviceAudio(
      mediaId: (map['mediaId'] as num?)?.toInt() ?? 0,
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      filePath: (map['filePath'] as String?) ?? '',
      dateModified: (map['dateModified'] as num?)?.toInt() ?? 0,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}
