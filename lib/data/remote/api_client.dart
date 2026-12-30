import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../local/kv_store.dart';
import '../local/response_cache_dao.dart';
import '../models/app_settings.dart';
import 'auth_token_manager.dart';
import 'interceptors/auth_interceptor.dart';
import 'interceptors/cache_interceptor.dart';
import 'interceptors/error_interceptor.dart';
import 'mock_adapter.dart';
import 'muse_api.dart';

/// Dio 客户端装配：错误映射 → 缓存 → 统一鉴权 三层拦截器 + 可切换的 Mock/真实适配器。
class ApiClient {
  ApiClient({
    required ResponseCacheStore cacheStore,
    required KeyValueStorage storage,
    required AppSettings settings,
    Duration mockDelay = const Duration(milliseconds: 260),
    HttpClientAdapter? ioAdapter,
    MockAdapter? mockAdapter,
  }) : _settings = settings {
    dio = Dio(
      BaseOptions(
        baseUrl: settings.effectiveBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 10),
        responseType: ResponseType.json,
        headers: {'Accept': 'application/json'},
      ),
    );
    _realAdapter = ioAdapter ?? IOHttpClientAdapter();
    _mockAdapter = mockAdapter ?? MockAdapter(delay: mockDelay);
    dio.httpClientAdapter = settings.apiMode == ApiMode.mock ? _mockAdapter : _realAdapter;

    tokenManager = AuthTokenManager(storage: storage);
    api = MuseApi(dio, tokenManager);
    tokenManager.bindFetcher(api.fetchTokens);

    dio.interceptors.addAll([
      ErrorInterceptor(),
      CacheInterceptor(store: cacheStore),
      AuthInterceptor(tokenManager: tokenManager, dio: dio),
    ]);
  }

  late final Dio dio;
  late final AuthTokenManager tokenManager;
  late final MuseApi api;

  late final HttpClientAdapter _realAdapter;
  late final MockAdapter _mockAdapter;
  AppSettings _settings;

  AppSettings get settings => _settings;

  Future<void> init() => tokenManager.init();

  void applySettings(AppSettings settings) {
    _settings = settings;
    dio.options.baseUrl = settings.effectiveBaseUrl;
    dio.httpClientAdapter = settings.apiMode == ApiMode.mock ? _mockAdapter : _realAdapter;
  }

  void close() {
    dio.close(force: true);
  }
}
