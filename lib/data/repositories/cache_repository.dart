import 'dart:io';

import 'package:path/path.dart' as p;

import '../local/cache_dao.dart';
import '../models/cache_entry.dart';

/// 音频缓存仓库（FR-18 / FR-19）：管理缓存文件与 sqflite 中的缓存元数据。
class CacheRepository {
  CacheRepository({required CacheDao cacheDao, required Directory cacheDirectory})
      : _dao = cacheDao,
        _directory = cacheDirectory;

  final CacheDao _dao;
  final Directory _directory;

  Directory get directory => _directory;

  /// 返回可播放的缓存文件；元数据存在但文件丢失时自动清理脏记录。
  Future<CacheEntry?> findPlayable(String trackId) async {
    final entry = await _dao.get(trackId);
    if (entry == null) return null;
    if (entry.cachePath.isNotEmpty && await File(entry.cachePath).exists()) {
      return entry;
    }
    await _dao.delete(trackId);
    return null;
  }

  Future<CacheEntry?> getEntry(String trackId) => _dao.get(trackId);

  Future<String> allocatePath(String trackId, {String extension = '.audio'}) async {
    if (!await _directory.exists()) {
      await _directory.create(recursive: true);
    }
    final safeId = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return p.join(_directory.path, '$safeId$extension');
  }

  Future<CacheEntry> saveEntry({
    required String trackId,
    required String path,
    required int sizeBytes,
    required int ttlMs,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = CacheEntry(
      trackId: trackId,
      cachePath: path,
      sizeBytes: sizeBytes,
      expireAt: ttlMs > 0 ? now + ttlMs : 0,
      updatedAt: now,
    );
    await _dao.upsert(entry);
    return entry;
  }

  Future<List<CacheEntry>> allEntries() => _dao.all();

  Future<int> totalBytes() => _dao.totalBytes();

  /// 删除单个缓存（元数据 + 文件）。
  Future<void> deleteEntry(CacheEntry entry) async {
    await _dao.delete(entry.trackId);
    await _deleteFile(entry.cachePath);
  }

  /// 清理全部缓存（元数据 + 文件）。
  Future<void> clearAll() async {
    final entries = await _dao.all();
    for (final entry in entries) {
      await _deleteFile(entry.cachePath);
    }
    // 仍清理目录中可能残留的文件。
    try {
      if (await _directory.exists()) {
        await for (final entity in _directory.list()) {
          if (entity is File) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    await _dao.clear();
  }

  /// 清理过期条目（由设置页或启动时触发）。
  Future<int> purgeExpired() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entries = await _dao.all();
    var removed = 0;
    for (final entry in entries) {
      if (entry.isExpired(now)) {
        await deleteEntry(entry);
        removed++;
      }
    }
    return removed;
  }

  Future<void> _deleteFile(String path) async {
    if (path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 文件删除失败不影响元数据清理。
    }
  }
}
