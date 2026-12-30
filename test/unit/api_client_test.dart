import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:museplay/core/errors.dart';
import 'package:museplay/data/local/response_cache_dao.dart';
import 'package:museplay/data/models/app_settings.dart';
import 'package:museplay/data/remote/api_client.dart';
import 'package:museplay/data/remote/cache_policy.dart';
import 'package:museplay/data/remote/error_mapper.dart';
import 'package:museplay/data/remote/interceptors/auth_interceptor.dart';

import 'fakes.dart';

void _seedValidToken(FakeKeyValueStorage storage, {String token = 'seeded-token'}) {
  storage.values['auth_tokens'] = jsonEncode({
    'accessToken': token,
    'refreshToken': 'seeded-refresh',
    'expiresAt': DateTime.now().millisecondsSinceEpoch + 3600000,
  });
}

ApiClient _serverClient({
  required ScriptedAdapter adapter,
  FakeKeyValueStorage? storage,
  FakeCacheStore? cache,
}) {
  return ApiClient(
    cacheStore: cache ?? FakeCacheStore(),
    storage: storage ?? FakeKeyValueStorage(),
    settings: const AppSettings(apiMode: ApiMode.server, serverBaseUrl: 'https://api.test.local/api/v1'),
    mockDelay: Duration.zero,
    ioAdapter: adapter,
  );
}

Map<String, dynamic> _playlistJson(String id, {String? name}) => {
      'id': id,
      'name': name ?? '歌单$id',
      'description': '简介$id',
      'coverUrl': 'https://img.test/$id.jpg',
      'trackCount': 2,
    };

Map<String, dynamic> _recommendData(String id, {String? name}) => {
      'items': [_playlistJson(id, name: name)],
      'total': 1,
    };

Future<DioException> _captureDioError(Future<Object?> future) async {
  try {
    await future;
  } on DioException catch (error) {
    return error;
  }
  fail('应当抛出 DioException');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CachePolicy', () {
    test('按接口路径与方法返回缓存规则', () {
      final recommend = CachePolicy.ruleFor('/playlists/recommend', 'GET');
      expect(recommend.ttl, const Duration(minutes: 5));
      expect(recommend.allowStale, isTrue);

      final detail = CachePolicy.ruleFor('/playlists/pl_1', 'GET');
      expect(detail.ttl, const Duration(hours: 24));
      expect(detail.allowStale, isTrue);

      final source = CachePolicy.ruleFor('/tracks/t1/source', 'GET');
      expect(source.ttl, const Duration(minutes: 5));
      expect(source.allowStale, isFalse);

      final lyric = CachePolicy.ruleFor('/tracks/t1/lyric', 'GET');
      expect(lyric.ttl, const Duration(days: 7));
      expect(lyric.allowStale, isTrue);

      final search = CachePolicy.ruleFor('/search', 'GET');
      expect(search.ttl, const Duration(seconds: 60));
      expect(search.allowStale, isFalse);
    });

    test('写操作、鉴权接口与未知路径不缓存', () {
      expect(CachePolicy.ruleFor('/playlists/recommend', 'POST').ttl, isNull);
      expect(CachePolicy.ruleFor('/auth/token', 'GET').ttl, isNull);
      expect(CachePolicy.ruleFor('/playlists/pl_1/tracks', 'GET').ttl, isNull);
      expect(CachePolicy.ruleFor('/unknown', 'GET').ttl, isNull);
    });

    test('缓存键忽略空参数并按参数名排序', () {
      final options = RequestOptions(
        path: '/search',
        method: 'get',
        queryParameters: {'b': '2', 'a': '1', 'empty': null},
      );
      expect(CachePolicy.cacheKey(options), 'GET /search?a=1&b=2');

      final plain = RequestOptions(path: '/playlists/recommend', method: 'GET');
      expect(CachePolicy.cacheKey(plain), 'GET /playlists/recommend');
    });
  });

  group('统一鉴权拦截器（FR-21）', () {
    test('首次请求自动获取设备令牌并注入 Authorization 头', () async {
      final storage = FakeKeyValueStorage();
      final adapter = ScriptedAdapter([
        (options) {
          expect(options.path, '/auth/token');
          expect(options.extra[AuthInterceptor.skipAuthKey], isTrue);
          expect(options.headers['Authorization'], isNull);
          final body = options.data as Map;
          expect((body['deviceId'] as String).isNotEmpty, isTrue);
          return okBody({
            'access_token': 'token-1',
            'refresh_token': 'refresh-1',
            'expires_in': 3600,
          });
        },
        (options) {
          expect(options.path, '/playlists/recommend');
          expect(options.headers['Authorization'], 'Bearer token-1');
          return okBody(_recommendData('p1'));
        },
      ]);
      final client = _serverClient(adapter: adapter, storage: storage);
      await client.init();

      final result = await client.api.fetchRecommendedPlaylists();
      expect(result.data.single.id, 'p1');
      expect(adapter.requests.length, 2);
      expect(storage.values['device_id'], isNotEmpty);
      expect(storage.values['auth_tokens'], contains('token-1'));
      client.close();
    });

    test('业务码 40100 自动刷新令牌并重放原请求一次', () async {
      final storage = FakeKeyValueStorage();
      final cache = FakeCacheStore();
      final adapter = ScriptedAdapter([
        (_) => okBody({
              'access_token': 't1',
              'refresh_token': 'r1',
              'expires_in': 3600,
            }),
        (_) => errorBody(200, ErrorMapper.codeTokenExpired),
        (options) {
          expect(options.path, '/auth/token');
          expect((options.data as Map)['refreshToken'], 'r1');
          return okBody({
            'access_token': 't2',
            'refresh_token': 'r2',
            'expires_in': 3600,
          });
        },
        (options) {
          expect(options.path, '/playlists/recommend');
          expect(options.headers['Authorization'], 'Bearer t2');
          return okBody(_recommendData('p2'));
        },
      ]);
      final client = _serverClient(adapter: adapter, storage: storage, cache: cache);
      await client.init();

      final result = await client.api.fetchRecommendedPlaylists();
      expect(result.data.single.id, 'p2');
      expect(result.fromCache, isFalse);
      expect(adapter.requests.length, 4);
      expect(adapter.authorizations[1], 'Bearer t1');
      expect(adapter.authorizations[3], 'Bearer t2');
      expect(adapter.requests[3].headers['Authorization'], 'Bearer t2');
      expect(storage.values['auth_tokens'], contains('"accessToken":"t2"'));
      expect(cache.putCount, 1);
      client.close();
    });

    test('刷新后仍返回 40100 时不再无限重试', () async {
      final storage = FakeKeyValueStorage();
      final adapter = ScriptedAdapter([
        (_) => okBody({'access_token': 't1', 'refresh_token': 'r1', 'expires_in': 3600}),
        (_) => errorBody(200, ErrorMapper.codeTokenExpired),
        (_) => okBody({'access_token': 't2', 'refresh_token': 'r2', 'expires_in': 3600}),
        (_) => errorBody(200, ErrorMapper.codeTokenExpired),
      ]);
      final client = _serverClient(adapter: adapter, storage: storage);
      await client.init();

      final error = await _captureDioError(client.api.fetchRecommendedPlaylists());
      expect(error.error, isA<AppError>());
      expect((error.error! as AppError).type, AppErrorType.auth);
      expect(adapter.requests.length, 4);
      client.close();
    });

    test('刷新令牌接口失败时返回统一鉴权失效错误且不会死锁', () async {
      final storage = FakeKeyValueStorage();
      final adapter = ScriptedAdapter([
        (_) => errorBody(401, ErrorMapper.codeTokenExpired),
        (options) {
          expect(options.path, '/tracks/t1/lyric');
          return errorBody(200, ErrorMapper.codeTokenExpired);
        },
        (_) => errorBody(401, ErrorMapper.codeTokenExpired),
      ]);
      final client = _serverClient(adapter: adapter, storage: storage);
      await client.init();

      final error = await _captureDioError(
        client.api.fetchLyric('t1').timeout(const Duration(seconds: 5)),
      );
      final appError = error.error! as AppError;
      expect(appError.type, AppErrorType.auth);
      expect(appError.message, '登录状态已失效，请稍后重试');
      expect(adapter.requests.length, 3);
      client.close();
    });

    test('并发请求共享同一次令牌刷新', () async {
      final storage = FakeKeyValueStorage();
      final adapter = ScriptedAdapter([
        (_) => okBody({'access_token': 'shared-token', 'refresh_token': 'r', 'expires_in': 3600}),
        (options) {
          expect(options.headers['Authorization'], 'Bearer shared-token');
          return okBody({'trackId': options.path.split('/')[2], 'lyric': '[00:01.00]一'});
        },
        (options) {
          expect(options.headers['Authorization'], 'Bearer shared-token');
          return okBody({'trackId': options.path.split('/')[2], 'lyric': '[00:01.00]二'});
        },
      ]);
      final client = _serverClient(adapter: adapter, storage: storage);
      await client.init();

      final results = await Future.wait([
        client.api.fetchLyric('t1'),
        client.api.fetchLyric('t2'),
      ]);
      expect(results[0].data, '[00:01.00]一');
      expect(results[1].data, '[00:01.00]二');
      final tokenRequests = adapter.requests.where((r) => r.path == '/auth/token').length;
      expect(tokenRequests, 1);
      expect(adapter.requests.length, 3);
      client.close();
    });
  });

  group('缓存拦截器（FR-19 / FR-20）', () {
    test('有效缓存直接命中不发请求，forceRefresh 回源并刷新缓存', () async {
      final storage = FakeKeyValueStorage();
      _seedValidToken(storage);
      final cache = FakeCacheStore();
      cache.entries['GET /playlists/recommend'] = ResponseCacheEntry(
        body: jsonEncode({
          'code': 0,
          'message': 'ok',
          'data': _recommendData('cached', name: '缓存歌单'),
        }),
        expiresAt: DateTime.now().millisecondsSinceEpoch + 60000,
      );
      final adapter = ScriptedAdapter([
        (options) {
          expect(options.path, '/playlists/recommend');
          return okBody(_recommendData('fresh', name: '新歌单'));
        },
      ]);
      final client = _serverClient(adapter: adapter, storage: storage, cache: cache);
      await client.init();

      final hit = await client.api.fetchRecommendedPlaylists();
      expect(hit.fromCache, isTrue);
      expect(hit.stale, isFalse);
      expect(hit.data.single.name, '缓存歌单');
      expect(adapter.requests, isEmpty);

      final refreshed = await client.api.fetchRecommendedPlaylists(forceRefresh: true);
      expect(refreshed.fromCache, isFalse);
      expect(refreshed.stale, isFalse);
      expect(refreshed.data.single.name, '新歌单');
      expect(adapter.requests.length, 1);
      expect(cache.putCount, 1);
      expect(cache.entries['GET /playlists/recommend']!.body, contains('新歌单'));
      client.close();
    });

    test('过期缓存 + 网络异常时降级返回 stale 数据（FR-20）', () async {
      final storage = FakeKeyValueStorage();
      _seedValidToken(storage);
      final cache = FakeCacheStore();
      cache.entries['GET /playlists/recommend'] = ResponseCacheEntry(
        body: jsonEncode({
          'code': 0,
          'message': 'ok',
          'data': _recommendData('cached', name: '缓存歌单'),
        }),
        expiresAt: DateTime.now().millisecondsSinceEpoch - 1000,
      );
      final adapter = ScriptedAdapter([
        (_) => throw SocketException('offline'),
      ]);
      final client = _serverClient(adapter: adapter, storage: storage, cache: cache);
      await client.init();

      final result = await client.api.fetchRecommendedPlaylists();
      expect(result.stale, isTrue);
      expect(result.fromCache, isTrue);
      expect(result.data.single.name, '缓存歌单');
      expect(adapter.requests.length, 1);
      client.close();
    });

    test('服务端可重试错误（503 / 50000）同样触发过期缓存降级', () async {
      final storage = FakeKeyValueStorage();
      _seedValidToken(storage);
      final cache = FakeCacheStore();
      cache.entries['GET /playlists/pl_1'] = ResponseCacheEntry(
        body: jsonEncode({
          'code': 0,
          'message': 'ok',
          'data': {
            'id': 'pl_1',
            'name': '缓存歌单',
            'description': '',
            'coverUrl': null,
            'trackCount': 0,
            'tracks': <Object?>[],
          },
        }),
        expiresAt: DateTime.now().millisecondsSinceEpoch - 1000,
      );
      final adapter = ScriptedAdapter([
        (_) => errorBody(503, ErrorMapper.codeServerError, 'busy'),
      ]);
      final client = _serverClient(adapter: adapter, storage: storage, cache: cache);
      await client.init();

      final result = await client.api.fetchPlaylistDetail('pl_1');
      expect(result.stale, isTrue);
      expect(result.fromCache, isTrue);
      expect(result.data.playlist.name, '缓存歌单');
      client.close();
    });

    test('不允许 stale 降级的搜索接口在网络失败时直接报错', () async {
      final storage = FakeKeyValueStorage();
      _seedValidToken(storage);
      final cache = FakeCacheStore();
      cache.entries['GET /search?q=abc'] = ResponseCacheEntry(
        body: jsonEncode({
          'code': 0,
          'message': 'ok',
          'data': {'tracks': <Object?>[], 'playlists': <Object?>[]},
        }),
        expiresAt: DateTime.now().millisecondsSinceEpoch - 1000,
      );
      final adapter = ScriptedAdapter([
        (_) => throw SocketException('offline'),
      ]);
      final client = _serverClient(adapter: adapter, storage: storage, cache: cache);
      await client.init();

      final error = await _captureDioError(client.api.searchOnline('abc'));
      final appError = error.error! as AppError;
      expect(appError.type, AppErrorType.network);
      expect(appError.message, '网络连接失败，请检查网络后重试');
      client.close();
    });

    test('写操作不写入响应缓存', () async {
      final storage = FakeKeyValueStorage();
      _seedValidToken(storage);
      final cache = FakeCacheStore();
      final adapter = ScriptedAdapter([
        (_) => okBody({'id': 'p1', 'name': '新歌单'}),
        (_) => okBody({'ok': true, 'trackId': 't1'}),
      ]);
      final client = _serverClient(adapter: adapter, storage: storage, cache: cache);
      await client.init();

      await client.api.createRemotePlaylist(playlistId: 'p1', name: '新歌单');
      await client.api.favoriteRemote('t1');
      expect(cache.putCount, 0);
      expect(adapter.requests[0].method, 'POST');
      expect(adapter.requests[1].method, 'POST');
      client.close();
    });
  });

  group('集中错误映射（FR-22）', () {
    test('业务错误码映射为集中文案，不暴露原始码值', () async {
      final storage = FakeKeyValueStorage();
      _seedValidToken(storage);
      final adapter = ScriptedAdapter([
        (_) => errorBody(200, ErrorMapper.codeBadRequest),
        (_) => errorBody(200, 987654321, 'internal detail'),
        (_) => errorBody(404, ErrorMapper.codeNotFound),
      ]);
      final client = _serverClient(adapter: adapter, storage: storage);
      await client.init();

      final badRequest = await _captureDioError(client.api.fetchTrackSource('t1'));
      final badRequestError = badRequest.error! as AppError;
      expect(badRequestError.type, AppErrorType.business);
      expect(badRequestError.message, '请求参数有误，请稍后重试');
      expect(badRequestError.code, ErrorMapper.codeBadRequest);
      expect(badRequestError.retryable, isFalse);

      final unknown = await _captureDioError(client.api.fetchTrackSource('t1'));
      final unknownError = unknown.error! as AppError;
      expect(unknownError.message, '服务开小差了，请稍后重试');
      expect(unknownError.message.contains('987654321'), isFalse);
      expect(unknownError.retryable, isTrue);

      final notFound = await _captureDioError(client.api.fetchPlaylistDetail('missing'));
      final notFoundError = notFound.error! as AppError;
      expect(notFoundError.type, AppErrorType.business);
      expect(notFoundError.message, '内容不存在或已下架');
      client.close();
    });
  });

  group('Mock 模式（内置示例数据）', () {
    test('8 个接口全部可用且走完整拦截器链', () async {
      final storage = FakeKeyValueStorage();
      final cache = FakeCacheStore();
      final client = ApiClient(
        cacheStore: cache,
        storage: storage,
        settings: const AppSettings(apiMode: ApiMode.mock),
        mockDelay: Duration.zero,
      );
      await client.init();

      // IF-02 推荐歌单（首次回源，第二次命中缓存）
      final recommended = await client.api.fetchRecommendedPlaylists();
      expect(recommended.data.length, 6);
      expect(recommended.fromCache, isFalse);
      expect(recommended.stale, isFalse);
      final cached = await client.api.fetchRecommendedPlaylists();
      expect(cached.fromCache, isTrue);
      expect(cached.data.length, 6);

      // IF-03 歌单详情
      final detail = await client.api.fetchPlaylistDetail('pl_morning');
      expect(detail.data.playlist.name, '清晨序曲');
      expect(detail.data.tracks.length, 6);
      expect(detail.data.tracks.every((t) => t.isOnline), isTrue);
      expect(detail.data.playlist.trackCount, 6);

      // IF-04 播放地址
      final source = await client.api.fetchTrackSource('t_1001');
      expect(source.url, contains('SoundHelix-Song'));
      expect(source.expireAt, greaterThan(DateTime.now().millisecondsSinceEpoch));

      // IF-05 歌词
      final lyric = await client.api.fetchLyric('t_1001');
      expect(lyric.data, contains('[00:00.00]'));
      expect(lyric.data, contains('[ti:'));

      // IF-06 在线搜索
      final search = await client.api.searchOnline('夜');
      expect(search.data.tracks, isNotEmpty);
      expect(search.data.playlists, isNotEmpty);
      final empty = await client.api.searchOnline('zzzz-no-match');
      expect(empty.data.tracks, isEmpty);
      expect(empty.data.playlists, isEmpty);

      // IF-07 用户歌单增删改
      await client.api.createRemotePlaylist(playlistId: 'user_1', name: '我的歌单');
      await client.api.renameRemotePlaylist('user_1', '新名字');
      await client.api.addRemotePlaylistTracks('user_1', ['t_1001', 't_1002']);
      await client.api.removeRemotePlaylistTrack('user_1', 't_1001');
      await client.api.deleteRemotePlaylist('user_1');

      // IF-08 收藏 / 取消收藏
      await client.api.favoriteRemote('t_1001');
      await client.api.unfavoriteRemote('t_1001');

      // IF-01 令牌已在首次请求时获取并持久化
      expect(storage.values['device_id'], isNotEmpty);
      expect(storage.values['auth_tokens'], contains('mock-access-token-v1'));

      // 不存在的歌单映射为“内容不存在或已下架”
      final missing = await _captureDioError(client.api.fetchPlaylistDetail('missing'));
      final missingError = missing.error! as AppError;
      expect(missingError.type, AppErrorType.business);
      expect(missingError.code, ErrorMapper.codeNotFound);
      expect(missingError.message, '内容不存在或已下架');

      client.close();
    });
  });
}
