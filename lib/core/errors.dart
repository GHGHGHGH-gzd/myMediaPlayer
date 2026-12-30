enum AppErrorType {
  auth,
  network,
  business,
  data,
  unknown,
}

/// 统一的业务错误模型：拦截器把网络异常与服务端错误统一映射为该类型，
/// 页面层只需要读取 [message] 展示，不接触原始错误码。
class AppError implements Exception {
  const AppError({
    required this.type,
    required this.message,
    this.code,
    this.retryable = false,
  });

  final AppErrorType type;
  final String message;
  final int? code;
  final bool retryable;

  factory AppError.auth({String message = '登录状态已失效，请重试', int? code}) =>
      AppError(type: AppErrorType.auth, message: message, code: code, retryable: true);

  factory AppError.network({String message = '网络连接失败，请检查网络后重试', int? code}) =>
      AppError(type: AppErrorType.network, message: message, code: code, retryable: true);

  factory AppError.business({
    required String message,
    int? code,
    bool retryable = false,
  }) =>
      AppError(type: AppErrorType.business, message: message, code: code, retryable: retryable);

  factory AppError.data({String message = '数据解析失败，已保留本地数据'}) =>
      AppError(type: AppErrorType.data, message: message);

  @override
  String toString() => 'AppError(${type.name}, code=$code, message=$message)';
}
