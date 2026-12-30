import 'package:dio/dio.dart';

import '../../../core/errors.dart';
import '../error_mapper.dart';

/// 错误映射拦截器（FR-22）：最外层统一把 HTTP 异常 / 网络异常 / 业务错误码
/// 转换为携带 [AppError] 的 DioException，业务层只读取 AppError。
class ErrorInterceptor extends Interceptor {
  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final data = response.data;
    if (data is Map) {
      final code = data['code'];
      if (code is num && code != 0) {
        final appError = ErrorMapper.mapBusinessCode(
          code.toInt(),
          serverMessage: data['message'] as String?,
        );
        handler.reject(
          DioException(
            requestOptions: response.requestOptions,
            response: response,
            type: DioExceptionType.badResponse,
            error: appError,
          ),
          true,
        );
        return;
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.error is AppError) {
      handler.next(err);
      return;
    }
    final appError = ErrorMapper.fromDio(err);
    handler.next(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: appError,
        stackTrace: err.stackTrace,
        message: err.message,
      ),
    );
  }
}
