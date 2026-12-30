import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../data/models/api_models.dart';
import '../../data/models/track.dart';
import '../../data/repositories/cache_repository.dart';

/// 在线音频的后台缓存下载器（FR-18）：同一曲目并发去重、先写临时文件再原子替换，
/// 下载完成后写入缓存元数据（sqflite cache_entries，可查可清）。
class CacheDownloader {
  CacheDownloader({required CacheRepository repository, Dio? dio})
      : _repository = repository,
        _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 10),
            ));

  static const Set<String> _audioExtensions = {
    '.mp3',
    '.m4a',
    '.aac',
    '.ogg',
    '.opus',
    '.wav',
    '.flac',
  };

  final CacheRepository _repository;
  final Dio _dio;
  final Map<String, Future<bool>> _inFlight = {};
  bool _disposed = false;

  bool isDownloading(String trackId) => _inFlight.containsKey(trackId);

  /// 后台缓存：不阻塞播放，失败静默，同一曲目只保留一个下载任务。
  void enqueue(Track track, TrackSourceInfo info) {
    if (_disposed || _inFlight.containsKey(track.id) || info.url.isEmpty) return;
    final future = _download(track, info);
    _inFlight[track.id] = future;
    unawaited(future.catchError((Object _) => false));
  }

  Future<bool> _download(Track track, TrackSourceInfo info) async {
    final uri = Uri.tryParse(info.url);
    if (uri == null || !uri.hasScheme) return false;
    String? tempPath;
    try {
      final existing = await _repository.findPlayable(track.id);
      if (existing != null) return true;
      if (_disposed) return false;

      final finalPath = await _repository.allocatePath(
        track.id,
        extension: _extensionOf(uri.path),
      );
      tempPath = '$finalPath.part';
      await _dio.download(info.url, tempPath, deleteOnError: true);
      if (_disposed) {
        await _safeDelete(tempPath);
        return false;
      }
      final tempFile = File(tempPath);
      final target = File(finalPath);
      if (await target.exists()) await target.delete();
      await tempFile.rename(finalPath);
      final actualSize = await target.length();
      await _repository.saveEntry(
        trackId: track.id,
        path: finalPath,
        sizeBytes: actualSize > 0 ? actualSize : (info.sizeBytes ?? 0),
        ttlMs: info.cacheTtlMs,
      );
      return true;
    } catch (_) {
      if (tempPath != null) await _safeDelete(tempPath);
      return false;
    } finally {
      _inFlight.remove(track.id);
    }
  }

  static String _extensionOf(String urlPath) {
    final dot = urlPath.lastIndexOf('.');
    if (dot >= 0) {
      final ext = urlPath.substring(dot).toLowerCase();
      if (_audioExtensions.contains(ext)) return ext;
    }
    return '.audio';
  }

  Future<void> _safeDelete(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 临时文件清理失败可忽略，下次下载会覆盖。
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _dio.close(force: true);
  }
}
