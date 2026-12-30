import 'package:dio/dio.dart';

import '../../../core/errors.dart';
import '../auth_token_manager.dart';
import '../error_mapper.dart';

/// 统一鉴权拦截器（FR-21）：注入 Bearer 令牌；令牌失效（HTTP 401 或业务码 40100）
/// 时自动刷新并重放原请求一次，页面层不感知鉴权细节。
class AuthInterceptor extends Interceptor {
  AuthInterceptor({required AuthTokenManager tokenManager, required Dio dio})
      : _tokenManager = tokenManager,
        _dio = dio;

  static const String skipAuthKey = 'skipAuth';
  static const String _retriedKey = '_authRetried';

  final AuthTokenManager _tokenManager;
  final Dio _dio;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra[skipAuthKey] == true) {
      handler.next(options);
      return;
    }
    final token = await _tokenManager.ensureAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final appError = ErrorMapper.fromDio(err);
    final isAuth = appError.type == AppErrorType.auth || err.response?.statusCode == 401;
    final alreadyRetried = err.requestOptions.extra[_retriedKey] == true;
    // 鉴权接口自身失败时不能再走刷新流程，否则会等待自己发起的刷新任务导致死锁。
    final isAuthEndpoint = err.requestOptions.extra[skipAuthKey] == true;
    if (!isAuth || alreadyRetried || isAuthEndpoint) {
      handler.next(err);
      return;
    }

    final newToken = await _tokenManager.refresh();
    if (newToken == null || newToken.isEmpty) {
      handler.next(
        DioException(
          requestOptions: err.requestOptions,
          response: err.response,
          type: err.type,
          error: authExpiredError(),
          stackTrace: err.stackTrace,
        ),
      );
      return;
    }

    final retryOptions = err.requestOptions;
    retryOptions.extra[_retriedKey] = true;
    retryOptions.headers['Authorization'] = 'Bearer $newToken';
    try {
      final response = await _dio.fetch<dynamic>(retryOptions);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    } catch (e) {
      handler.next(
        DioException(
          requestOptions: retryOptions,
          type: DioExceptionType.unknown,
          error: ErrorMapper.fromError(e),
        ),
      );
    }
  }
}
