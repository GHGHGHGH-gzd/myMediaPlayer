import 'package:dio/dio.dart';

import '../../core/errors.dart';

/// 集中维护的错误映射规则（FR-22、6.3）：把网络异常与服务端错误码统一映射为业务错误。
///
/// 说明：需求文档 Q-05 未给出服务端错误码表，以下码值为按文档分类口径定义的假设契约，
/// 对接真实后端时只需调整本表与 [mapBusinessCode]。
class ErrorMapper {
  ErrorMapper._();

  static const int codeTokenExpired = 40100;
  static const int codeForbidden = 40300;
  static const int codeBadRequest = 40001;
  static const int codeNotFound = 40401;
  static const int codeTooManyRequests = 42901;
  static const int codeServerError = 50000;

  static const Map<int, String> businessMessages = {
    codeBadRequest: '请求参数有误，请稍后重试',
    codeNotFound: '内容不存在或已下架',
    codeTooManyRequests: '操作过于频繁，请稍后再试',
    codeServerError: '服务暂时不可用，请稍后重试',
  };

  static bool isAuthCode(int? code) => code == codeTokenExpired || code == codeForbidden;

  static AppError mapBusinessCode(int code, {String? serverMessage}) {
    if (isAuthCode(code)) {
      if (code == codeForbidden) {
        return AppError.auth(code: code, message: '暂无访问权限，请稍后重试');
      }
      return AppError.auth(code: code, message: '登录状态已失效，正在为你重试');
    }
    final mapped = businessMessages[code];
    if (mapped != null) {
      return AppError.business(
        message: mapped,
        code: code,
        retryable: code == codeServerError || code == codeTooManyRequests,
      );
    }
    // 不向普通用户暴露原始业务码值。
    return AppError.business(message: '服务开小差了，请稍后重试', code: code, retryable: true);
  }

  static AppError fromDio(DioException error) {
    final existing = error.error;
    if (existing is AppError) return existing;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return AppError.network(message: '网络请求超时，请检查网络后重试', code: -1);
      case DioExceptionType.connectionError:
        return AppError.network(code: -2);
      case DioExceptionType.badCertificate:
        return AppError.network(message: '安全连接校验失败，请稍后重试', code: -3);
      case DioExceptionType.cancel:
        return AppError.network(message: '请求已取消', code: -4);
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode ?? 0;
        final data = error.response?.data;
        if (data is Map && data['code'] is num) {
          final code = (data['code'] as num).toInt();
          if (code != 0) {
            return mapBusinessCode(code, serverMessage: data['message'] as String?);
          }
        }
        if (status == 401 || status == 403) {
          return AppError.auth(code: status);
        }
        if (status >= 500) {
          return AppError.business(
            message: '服务暂时不可用，请稍后重试',
            code: codeServerError,
            retryable: true,
          );
        }
        if (status == 404) {
          return AppError.business(message: '内容不存在或已下架', code: codeNotFound);
        }
        return AppError.business(message: '请求失败，请稍后重试', code: status);
      case DioExceptionType.unknown:
        return AppError.network(code: -5);
    }
  }

  static AppError fromError(Object error) {
    if (error is AppError) return error;
    if (error is DioException) return fromDio(error);
    return const AppError(type: AppErrorType.unknown, message: '操作失败，请稍后重试');
  }

  static String messageOf(Object error) => fromError(error).message;
}
