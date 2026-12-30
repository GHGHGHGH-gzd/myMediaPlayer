import '../../core/constants.dart';

enum ApiMode {
  /// 内置示例数据：走完整 Dio 拦截器链，由 MockAdapter 提供 8 个接口的示例响应。
  mock,

  /// 对接真实后端（baseUrl 由用户配置）。
  server,
}

/// 应用设置（存于 kv_store）。
class AppSettings {
  const AppSettings({
    this.apiMode = ApiMode.mock,
    this.serverBaseUrl = AppConstants.defaultServerBaseUrl,
    this.autoCacheOnline = true,
  });

  final ApiMode apiMode;
  final String serverBaseUrl;
  final bool autoCacheOnline;

  String get effectiveBaseUrl =>
      apiMode == ApiMode.mock ? AppConstants.mockBaseUrl : serverBaseUrl;

  AppSettings copyWith({
    ApiMode? apiMode,
    String? serverBaseUrl,
    bool? autoCacheOnline,
  }) {
    return AppSettings(
      apiMode: apiMode ?? this.apiMode,
      serverBaseUrl: serverBaseUrl ?? this.serverBaseUrl,
      autoCacheOnline: autoCacheOnline ?? this.autoCacheOnline,
    );
  }

  Map<String, Object?> toJson() => {
        'apiMode': apiMode.name,
        'serverBaseUrl': serverBaseUrl,
        'autoCacheOnline': autoCacheOnline,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      apiMode: json['apiMode'] == ApiMode.server.name ? ApiMode.server : ApiMode.mock,
      serverBaseUrl: (json['serverBaseUrl'] as String?) ?? AppConstants.defaultServerBaseUrl,
      autoCacheOnline: (json['autoCacheOnline'] as bool?) ?? true,
    );
  }
}
