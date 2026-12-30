import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:museplay/core/errors.dart';
import 'package:museplay/data/remote/error_mapper.dart';

void main() {
  RequestOptions options() => RequestOptions(path: '/test');

  group('mapBusinessCode', () {
    test('鉴权类错误码映射为 auth', () {
      expect(ErrorMapper.isAuthCode(ErrorMapper.codeTokenExpired), isTrue);
      expect(ErrorMapper.isAuthCode(ErrorMapper.codeForbidden), isTrue);
      expect(ErrorMapper.isAuthCode(ErrorMapper.codeBadRequest), isFalse);

      final expired = ErrorMapper.mapBusinessCode(ErrorMapper.codeTokenExpired);
      expect(expired.type, AppErrorType.auth);
      expect(expired.message, '登录状态已失效，正在为你重试');

      final forbidden = ErrorMapper.mapBusinessCode(ErrorMapper.codeForbidden);
      expect(forbidden.type, AppErrorType.auth);
      expect(forbidden.message, '暂无访问权限，请稍后重试');
    });

    test('业务码映射为集中文案且保留可重试标记', () {
      final badRequest = ErrorMapper.mapBusinessCode(ErrorMapper.codeBadRequest);
      expect(badRequest.type, AppErrorType.business);
      expect(badRequest.message, '请求参数有误，请稍后重试');
      expect(badRequest.retryable, isFalse);

      final notFound = ErrorMapper.mapBusinessCode(ErrorMapper.codeNotFound);
      expect(notFound.message, '内容不存在或已下架');
      expect(notFound.retryable, isFalse);

      final tooMany = ErrorMapper.mapBusinessCode(ErrorMapper.codeTooManyRequests);
      expect(tooMany.message, '操作过于频繁，请稍后再试');
      expect(tooMany.retryable, isTrue);

      final server = ErrorMapper.mapBusinessCode(ErrorMapper.codeServerError);
      expect(server.message, '服务暂时不可用，请稍后重试');
      expect(server.retryable, isTrue);
    });

    test('未知业务码不向用户暴露原始码值', () {
      final unknown = ErrorMapper.mapBusinessCode(987654321, serverMessage: 'raw server detail');
      expect(unknown.type, AppErrorType.business);
      expect(unknown.message, '服务开小差了，请稍后重试');
      expect(unknown.message.contains('987654321'), isFalse);
      expect(unknown.message.contains('raw server detail'), isFalse);
      expect(unknown.retryable, isTrue);
    });
  });

  group('fromDio', () {
    test('已有 AppError 原样透传', () {
      const appError = AppError(type: AppErrorType.data, message: '数据异常');
      final mapped = ErrorMapper.fromDio(
        DioException(requestOptions: options(), type: DioExceptionType.unknown, error: appError),
      );
      expect(identical(mapped, appError), isTrue);
    });

    test('各类超时映射为网络错误', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.transformTimeout,
      ]) {
        final mapped = ErrorMapper.fromDio(DioException(requestOptions: options(), type: type));
        expect(mapped.type, AppErrorType.network, reason: type.name);
        expect(mapped.message, '网络请求超时，请检查网络后重试');
        expect(mapped.code, -1);
      }
    });

    test('连接错误 / 证书 / 取消 / 未知错误映射', () {
      final connection = ErrorMapper.fromDio(
        DioException(requestOptions: options(), type: DioExceptionType.connectionError),
      );
      expect(connection.type, AppErrorType.network);
      expect(connection.message, '网络连接失败，请检查网络后重试');

      final cert = ErrorMapper.fromDio(
        DioException(requestOptions: options(), type: DioExceptionType.badCertificate),
      );
      expect(cert.type, AppErrorType.network);
      expect(cert.code, -3);

      final cancel = ErrorMapper.fromDio(
        DioException(requestOptions: options(), type: DioExceptionType.cancel),
      );
      expect(cancel.type, AppErrorType.network);
      expect(cancel.message, '请求已取消');

      final unknown = ErrorMapper.fromDio(
        DioException(requestOptions: options(), type: DioExceptionType.unknown, error: StateError('x')),
      );
      expect(unknown.type, AppErrorType.network);
      expect(unknown.code, -5);
    });

    test('badResponse 优先解析业务包裹中的 code', () {
      final mapped = ErrorMapper.fromDio(
        DioException(
          requestOptions: options(),
          type: DioExceptionType.badResponse,
          response: Response<dynamic>(
            requestOptions: options(),
            statusCode: 200,
            data: {'code': ErrorMapper.codeTooManyRequests, 'message': 'slow down', 'data': null},
          ),
        ),
      );
      expect(mapped.type, AppErrorType.business);
      expect(mapped.message, '操作过于频繁，请稍后再试');
      expect(mapped.code, ErrorMapper.codeTooManyRequests);
      expect(mapped.retryable, isTrue);
    });

    test('badResponse 无业务码时按 HTTP 状态映射', () {
      AppError mapStatus(int status, {Object? data}) {
        return ErrorMapper.fromDio(
          DioException(
            requestOptions: options(),
            type: DioExceptionType.badResponse,
            response: Response<dynamic>(
              requestOptions: options(),
              statusCode: status,
              data: data,
            ),
          ),
        );
      }

      expect(mapStatus(401).type, AppErrorType.auth);
      expect(mapStatus(403).type, AppErrorType.auth);

      final server = mapStatus(502);
      expect(server.type, AppErrorType.business);
      expect(server.code, ErrorMapper.codeServerError);
      expect(server.retryable, isTrue);

      final notFound = mapStatus(404);
      expect(notFound.type, AppErrorType.business);
      expect(notFound.code, ErrorMapper.codeNotFound);

      final other = mapStatus(418);
      expect(other.type, AppErrorType.business);
      expect(other.message, '请求失败，请稍后重试');
    });
  });

  group('fromError / messageOf', () {
    test('透传 AppError 与 DioException，未知异常给出兜底文案', () {
      const appError = AppError(type: AppErrorType.auth, message: '请重新登录');
      expect(ErrorMapper.messageOf(appError), '请重新登录');
      expect(
        ErrorMapper.messageOf(DioException(requestOptions: options(), type: DioExceptionType.connectionError)),
        '网络连接失败，请检查网络后重试',
      );
      expect(ErrorMapper.messageOf(ArgumentError('boom')), '操作失败，请稍后重试');
    });
  });
}
