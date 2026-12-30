import 'dart:io';

import '../../core/errors.dart';
import '../../data/models/track.dart';
import '../../data/repositories/cache_repository.dart';
import '../../data/remote/muse_api.dart';
import 'cache_downloader.dart';

class ResolvedSource {
  const ResolvedSource({
    required this.uri,
    this.fromCache = false,
    this.queuedForCache = false,
  });

  final Uri uri;

  /// 在线曲目命中了本地已缓存文件。
  final bool fromCache;

  /// 已提交后台缓存下载任务（不阻塞本次播放）。
  final bool queuedForCache;
}

abstract class TrackSourceResolver {
  Future<ResolvedSource> resolve(Track track);
}

/// 播放地址解析：本地曲目直读文件；在线曲目优先使用已缓存文件，
/// 否则请求 IF-04 音源地址，并在开启自动缓存时后台下载。
class SourceResolver implements TrackSourceResolver {
  SourceResolver({
    required MuseApi api,
    required CacheRepository cacheRepository,
    required CacheDownloader downloader,
    required bool Function() autoCacheOnline,
  })  : _api = api,
        _cache = cacheRepository,
        _downloader = downloader,
        _autoCacheOnline = autoCacheOnline;

  final MuseApi _api;
  final CacheRepository _cache;
  final CacheDownloader _downloader;
  final bool Function() _autoCacheOnline;

  @override
  Future<ResolvedSource> resolve(Track track) async {
    if (track.isLocal) {
      final path = track.filePath;
      if (path == null || path.isEmpty) {
        throw const AppError(type: AppErrorType.data, message: '本地文件路径缺失，无法播放');
      }
      if (!await File(path).exists()) {
        throw const AppError(type: AppErrorType.data, message: '本地文件已被移动或删除，无法播放');
      }
      return ResolvedSource(uri: Uri.file(path));
    }

    final cached = await _cache.findPlayable(track.id);
    if (cached != null) {
      return ResolvedSource(uri: Uri.file(cached.cachePath), fromCache: true);
    }

    final info = await _api.fetchTrackSource(track.id);
    final uri = Uri.tryParse(info.url);
    if (uri == null || !uri.hasScheme) {
      throw const AppError(type: AppErrorType.data, message: '音源地址无效，无法播放');
    }
    var queued = false;
    if (_autoCacheOnline()) {
      _downloader.enqueue(track, info);
      queued = true;
    }
    return ResolvedSource(uri: uri, queuedForCache: queued);
  }
}
