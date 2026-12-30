import '../../core/errors.dart';
import '../local/kv_store.dart';
import '../models/api_models.dart';

/// 令牌管理（IF-01、FR-21）：负责令牌的持久化、过期判断与并发安全的刷新。
class AuthTokenManager {
  AuthTokenManager({required KeyValueStorage storage}) : _storage = storage;

  static const String _tokensKey = 'auth_tokens';
  static const String _deviceIdKey = 'device_id';

  final KeyValueStorage _storage;
  Future<AuthTokens> Function({String? refreshToken})? _fetcher;

  AuthTokens? _tokens;
  Future<String?>? _refreshing;
  String? _deviceId;

  String get deviceId => _deviceId ?? '';

  void bindFetcher(Future<AuthTokens> Function({String? refreshToken}) fetcher) {
    _fetcher = fetcher;
  }

  Future<void> init() async {
    var deviceId = await _storage.getString(_deviceIdKey);
    if (deviceId == null || deviceId.isEmpty) {
      deviceId = _generateDeviceId();
      await _storage.setString(_deviceIdKey, deviceId);
    }
    _deviceId = deviceId;

    final json = await _storage.getJson(_tokensKey);
    if (json != null) {
      _tokens = AuthTokens.fromJson(json);
    }
  }

  /// 返回可用的 access token；过期或缺失时自动刷新（IF-01）。
  Future<String?> ensureAccessToken() async {
    final tokens = _tokens;
    if (tokens != null && tokens.accessToken.isNotEmpty && !tokens.isExpired(_now())) {
      return tokens.accessToken;
    }
    return refresh();
  }

  /// 刷新令牌；并发调用共享同一次刷新请求。
  Future<String?> refresh() {
    final inflight = _refreshing;
    if (inflight != null) return inflight;
    final future = _doRefresh();
    _refreshing = future;
    future.whenComplete(() {
      if (identical(_refreshing, future)) _refreshing = null;
    });
    return future;
  }

  Future<String?> _doRefresh() async {
    final fetcher = _fetcher;
    if (fetcher == null) return null;
    try {
      final tokens = await fetcher(refreshToken: _tokens?.refreshToken);
      if (tokens.accessToken.isEmpty) return null;
      _tokens = tokens;
      await _storage.setJson(_tokensKey, tokens.toJson());
      return tokens.accessToken;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    _tokens = null;
    await _storage.remove(_tokensKey);
  }

  int _now() => DateTime.now().millisecondsSinceEpoch;

  static String _generateDeviceId() {
    final now = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final randomA = (now.hashCode & 0xffffffff).toRadixString(16).padLeft(8, '0');
    final randomB = (DateTime.now().microsecondsSinceEpoch ~/ 7).toRadixString(16);
    return 'dev_${randomA}_${randomB}_${now.substring(now.length > 8 ? now.length - 8 : 0)}';
  }
}

/// 鉴权失败且刷新无效时向上抛出的统一错误。
AppError authExpiredError() => AppError.auth(message: '登录状态已失效，请稍后重试');
