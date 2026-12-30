import 'package:dio/dio.dart';

import '../../core/errors.dart';
import '../models/api_models.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import 'auth_token_manager.dart';
import 'interceptors/auth_interceptor.dart';
import 'interceptors/cache_interceptor.dart';

class CachedResult<T> {
  const CachedResult(this.data, {this.fromCache = false, this.stale = false});

  final T data;
  final bool fromCache;
  final bool stale;
}

/// 8 个 REST 接口（IF-01 ~ IF-08）的客户端封装。
///
/// 接口契约（需求 Q-01 未提供，以下为假设契约，对接真实后端时按此调整）：
/// - 统一响应包裹：{code: 0, message: 'ok', data: ...}，code != 0 为业务错误。
/// - IF-01 POST /auth/token               {deviceId, refreshToken?} -> {access_token, refresh_token, expires_in}
/// - IF-02 GET  /playlists/recommend      -> {items: PlaylistBrief[], total}
/// - IF-03 GET  /playlists/{id}           -> PlaylistDetail（含 tracks[]）
/// - IF-04 GET  /tracks/{id}/source       -> {url, expireAt, cacheTtlMs, bitrate, sizeBytes}
/// - IF-05 GET  /tracks/{id}/lyric        -> {trackId, lyric}
/// - IF-06 GET  /search?q=                -> {tracks: TrackDto[], playlists: PlaylistBrief[]}
/// - IF-07 POST/PUT/DELETE /playlists...  用户歌单增删改
/// - IF-08 POST/DELETE /favorites/{trackId}
class MuseApi {
  MuseApi(this._dio, this._tokenManager);

  final Dio _dio;
  final AuthTokenManager _tokenManager;

  // ---- IF-01 鉴权 / 令牌获取 ----

  Future<AuthTokens> fetchTokens({String? refreshToken}) async {
    final response = await _dio.post<dynamic>(
      '/auth/token',
      data: {
        'deviceId': _tokenManager.deviceId,
        if (refreshToken != null && refreshToken.isNotEmpty) 'refreshToken': refreshToken,
      },
      options: Options(extra: {AuthInterceptor.skipAuthKey: true}),
    );
    return AuthTokens.fromJson(_payload(response));
  }

  // ---- IF-02 歌单列表 / 推荐 ----

  Future<CachedResult<List<Playlist>>> fetchRecommendedPlaylists({bool forceRefresh = false}) async {
    final response = await _dio.get<dynamic>(
      '/playlists/recommend',
      options: Options(extra: {if (forceRefresh) CacheInterceptor.forceRefreshKey: true}),
    );
    final data = _payload(response);
    final playlists = <Playlist>[];
    final items = data['items'];
    if (items is List) {
      for (final item in items) {
        if (item is Map) {
          playlists.add(Playlist.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return CachedResult(
      playlists,
      fromCache: _fromCache(response),
      stale: _stale(response),
    );
  }

  // ---- IF-03 歌单详情 ----

  Future<CachedResult<PlaylistDetail>> fetchPlaylistDetail(String playlistId, {bool forceRefresh = false}) async {
    final response = await _dio.get<dynamic>(
      '/playlists/${Uri.encodeComponent(playlistId)}',
      options: Options(extra: {if (forceRefresh) CacheInterceptor.forceRefreshKey: true}),
    );
    final data = _payload(response);
    final playlist = Playlist.fromJson(data);
    final tracks = <Track>[];
    final rawTracks = data['tracks'];
    if (rawTracks is List) {
      for (final item in rawTracks) {
        if (item is Map) {
          final map = Map<String, dynamic>.from(item)..['source'] = TrackSource.online.name;
          tracks.add(Track.fromJson(map));
        }
      }
    }
    return CachedResult(
      PlaylistDetail(
        playlist: playlist.copyWith(trackCount: tracks.isNotEmpty ? tracks.length : playlist.trackCount),
        tracks: tracks,
      ),
      fromCache: _fromCache(response),
      stale: _stale(response),
    );
  }

  // ---- IF-04 曲目播放地址 / 音源信息 ----

  Future<TrackSourceInfo> fetchTrackSource(String trackId) async {
    final response = await _dio.get<dynamic>('/tracks/${Uri.encodeComponent(trackId)}/source');
    return TrackSourceInfo.fromJson(_payload(response));
  }

  // ---- IF-05 歌词查询 ----

  Future<CachedResult<String?>> fetchLyric(String trackId) async {
    final response = await _dio.get<dynamic>('/tracks/${Uri.encodeComponent(trackId)}/lyric');
    final data = _payload(response);
    return CachedResult(
      data['lyric'] as String?,
      fromCache: _fromCache(response),
      stale: _stale(response),
    );
  }

  // ---- IF-06 在线搜索 ----

  Future<CachedResult<OnlineSearchResult>> searchOnline(String keyword) async {
    final response = await _dio.get<dynamic>(
      '/search',
      queryParameters: {'q': keyword},
    );
    final data = _payload(response);
    final tracks = <Track>[];
    final rawTracks = data['tracks'];
    if (rawTracks is List) {
      for (final item in rawTracks) {
        if (item is Map) {
          final map = Map<String, dynamic>.from(item)..['source'] = TrackSource.online.name;
          tracks.add(Track.fromJson(map));
        }
      }
    }
    final playlists = <Playlist>[];
    final rawPlaylists = data['playlists'];
    if (rawPlaylists is List) {
      for (final item in rawPlaylists) {
        if (item is Map) {
          playlists.add(Playlist.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return CachedResult(
      OnlineSearchResult(tracks: tracks, playlists: playlists),
      fromCache: _fromCache(response),
      stale: _stale(response),
    );
  }

  // ---- IF-07 用户歌单增删改 ----

  Future<void> createRemotePlaylist({required String playlistId, required String name}) async {
    await _dio.post<dynamic>('/playlists', data: {'id': playlistId, 'name': name});
  }

  Future<void> renameRemotePlaylist(String playlistId, String name) async {
    await _dio.put<dynamic>(
      '/playlists/${Uri.encodeComponent(playlistId)}',
      data: {'name': name},
    );
  }

  Future<void> deleteRemotePlaylist(String playlistId) async {
    await _dio.delete<dynamic>('/playlists/${Uri.encodeComponent(playlistId)}');
  }

  Future<void> addRemotePlaylistTracks(String playlistId, List<String> trackIds) async {
    await _dio.post<dynamic>(
      '/playlists/${Uri.encodeComponent(playlistId)}/tracks',
      data: {'trackIds': trackIds},
    );
  }

  Future<void> removeRemotePlaylistTrack(String playlistId, String trackId) async {
    await _dio.delete<dynamic>(
      '/playlists/${Uri.encodeComponent(playlistId)}/tracks/${Uri.encodeComponent(trackId)}',
    );
  }

  // ---- IF-08 收藏 / 取消收藏 ----

  Future<void> favoriteRemote(String trackId) async {
    await _dio.post<dynamic>('/favorites/${Uri.encodeComponent(trackId)}');
  }

  Future<void> unfavoriteRemote(String trackId) async {
    await _dio.delete<dynamic>('/favorites/${Uri.encodeComponent(trackId)}');
  }

  Map<String, dynamic> _payload(Response<dynamic> response) {
    final data = response.data;
    if (data is Map) {
      final payload = data['data'];
      if (payload is Map) return Map<String, dynamic>.from(payload);
    }
    throw AppError.data(message: '响应数据格式异常');
  }

  bool _fromCache(Response<dynamic> response) => response.extra[CacheInterceptor.fromCacheKey] == true;

  bool _stale(Response<dynamic> response) => response.extra[CacheInterceptor.staleKey] == true;
}
