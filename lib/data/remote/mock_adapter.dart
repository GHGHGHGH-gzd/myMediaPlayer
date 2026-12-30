import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'mock_data.dart';

/// Mock HTTP 适配器：让 8 个 REST 接口在无后端时也完整走一遍 Dio 拦截器链
/// （鉴权、缓存、错误映射），保证 Mock 模式与真实后端模式的调用路径一致。
class MockAdapter implements HttpClientAdapter {
  MockAdapter({this.delay = const Duration(milliseconds: 260)});

  final Duration delay;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final extraDelay = options.extra['mockDelay'];
    final effectiveDelay = extraDelay is Duration ? extraDelay : delay;
    if (effectiveDelay > Duration.zero) {
      await Future<void>.delayed(effectiveDelay);
    }

    final method = options.method.toUpperCase();
    final segments = options.path.split('/').where((s) => s.isNotEmpty).toList();
    final body = options.data is Map ? Map<String, dynamic>.from(options.data as Map) : const <String, dynamic>{};

    // IF-01 鉴权 / 令牌获取
    if (method == 'POST' && _matches(segments, ['auth', 'token'])) {
      return _ok({
        'access_token': 'mock-access-token-v1',
        'refresh_token': 'mock-refresh-token-v1',
        'expires_in': 3600,
      });
    }

    // IF-02 歌单列表 / 推荐
    if (method == 'GET' && _matches(segments, ['playlists', 'recommend'])) {
      final items = [
        for (final p in MockData.playlists)
          {
            'id': p.id,
            'name': p.name,
            'description': p.description,
            'coverUrl': p.coverUrl,
            'trackCount': p.trackCount,
          },
      ];
      return _ok({'items': items, 'total': items.length});
    }

    // IF-03 歌单详情
    if (method == 'GET' && segments.length == 2 && segments[0] == 'playlists') {
      final playlist = MockData.playlistById(segments[1]);
      if (playlist == null) return _notFound();
      return _ok(_playlistDetailJson(playlist));
    }

    // IF-04 曲目播放地址 / 音源信息
    if (method == 'GET' && segments.length == 3 && segments[0] == 'tracks' && segments[2] == 'source') {
      final trackId = segments[1];
      if (MockData.trackById(trackId) == null) return _notFound();
      final now = DateTime.now().millisecondsSinceEpoch;
      return _ok({
        'url': MockData.audioUrlFor(trackId),
        'expireAt': now + const Duration(hours: 6).inMilliseconds,
        'cacheTtlMs': const Duration(days: 7).inMilliseconds,
        'bitrate': 128000,
        'sizeBytes': 6 * 1024 * 1024,
      });
    }

    // IF-05 歌词查询
    if (method == 'GET' && segments.length == 3 && segments[0] == 'tracks' && segments[2] == 'lyric') {
      final trackId = segments[1];
      if (MockData.trackById(trackId) == null) return _notFound();
      return _ok({'trackId': trackId, 'lyric': MockData.lyricFor(trackId)});
    }

    // IF-06 在线搜索
    if (method == 'GET' && _matches(segments, ['search'])) {
      final q = (options.queryParameters['q'] ?? '').toString();
      final tracks = MockData.searchTracks(q);
      final playlists = MockData.searchPlaylists(q);
      return _ok({
        'tracks': [for (final t in tracks) _trackJson(t)],
        'playlists': [
          for (final p in playlists)
            {
              'id': p.id,
              'name': p.name,
              'description': p.description,
              'coverUrl': p.coverUrl,
              'trackCount': p.trackCount,
            },
        ],
      });
    }

    // IF-07 用户歌单增删改
    if (method == 'POST' && _matches(segments, ['playlists'])) {
      return _ok({
        'id': (body['id'] ?? 'remote_${DateTime.now().millisecondsSinceEpoch}').toString(),
        'name': (body['name'] ?? '').toString(),
      });
    }
    if (method == 'PUT' && segments.length == 2 && segments[0] == 'playlists') {
      return _ok({'id': segments[1], 'name': (body['name'] ?? '').toString()});
    }
    if (method == 'DELETE' && segments.length == 2 && segments[0] == 'playlists') {
      return _ok({'ok': true});
    }
    if (method == 'POST' && segments.length == 3 && segments[0] == 'playlists' && segments[2] == 'tracks') {
      return _ok({'ok': true, 'count': (body['trackIds'] is List) ? (body['trackIds'] as List).length : 0});
    }
    if (method == 'DELETE' && segments.length == 4 && segments[0] == 'playlists' && segments[2] == 'tracks') {
      return _ok({'ok': true});
    }

    // IF-08 收藏 / 取消收藏
    if ((method == 'POST' || method == 'DELETE') &&
        segments.length == 2 &&
        segments[0] == 'favorites') {
      return _ok({'ok': true, 'trackId': segments[1]});
    }

    return _json(404, {'code': 40401, 'message': 'not found', 'data': null});
  }

  Map<String, dynamic> _playlistDetailJson(dynamic playlist) {
    final tracks = MockData.tracksOfPlaylist(playlist.id as String);
    return {
      'id': playlist.id,
      'name': playlist.name,
      'description': playlist.description,
      'coverUrl': playlist.coverUrl,
      'trackCount': tracks.length,
      'tracks': [for (final t in tracks) _trackJson(t)],
    };
  }

  Map<String, dynamic> _trackJson(dynamic track) {
    return {
      'id': track.id,
      'title': track.title,
      'artist': track.artist,
      'album': track.album,
      'durationMs': track.durationMs,
      'coverUrl': track.coverUrl,
    };
  }

  bool _matches(List<String> segments, List<String> expected) {
    if (segments.length != expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (segments[i] != expected[i]) return false;
    }
    return true;
  }

  ResponseBody _ok(Object? data) => _json(200, {'code': 0, 'message': 'ok', 'data': data});

  ResponseBody _notFound() => _json(404, {'code': 40401, 'message': 'not found', 'data': null});

  ResponseBody _json(int statusCode, Map<String, dynamic> body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
