/// 缓存元数据（表 6-1）：曲目 ID、缓存路径、大小、有效期、更新时间。
class CacheEntry {
  const CacheEntry({
    required this.trackId,
    required this.cachePath,
    required this.sizeBytes,
    required this.expireAt,
    required this.updatedAt,
  });

  final String trackId;
  final String cachePath;
  final int sizeBytes;

  /// 过期时间（毫秒时间戳），0 表示永不过期。
  final int expireAt;
  final int updatedAt;

  bool isExpired(int nowMs) => expireAt > 0 && expireAt <= nowMs;

  Map<String, Object?> toDbMap() {
    return {
      'track_id': trackId,
      'cache_path': cachePath,
      'size_bytes': sizeBytes,
      'expire_at': expireAt,
      'updated_at': updatedAt,
    };
  }

  factory CacheEntry.fromDbMap(Map<String, Object?> map) {
    return CacheEntry(
      trackId: map['track_id'] as String,
      cachePath: (map['cache_path'] as String?) ?? '',
      sizeBytes: (map['size_bytes'] as num?)?.toInt() ?? 0,
      expireAt: (map['expire_at'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
    );
  }
}
