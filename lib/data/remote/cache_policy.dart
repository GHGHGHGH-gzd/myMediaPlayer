import 'package:dio/dio.dart';

/// 单个接口的缓存规则。
class CacheRule {
  const CacheRule({required this.ttl, required this.allowStale});

  /// null 表示不缓存。
  final Duration? ttl;

  /// 网络异常时是否允许降级返回过期缓存（FR-20 弱网降级）。
  final bool allowStale;
}

/// 接口缓存策略（FR-19、6.2 缓存倾向）。
///
/// 需求未给出各接口缓存有效期（Q-01 待确认），以下 TTL 为按"短时 / 可缓存"口径设定的默认值。
class CachePolicy {
  CachePolicy._();

  static const _noStore = CacheRule(ttl: null, allowStale: false);

  static final _playlistDetailPattern = RegExp(r'^/playlists/[^/]+$');
  static final _trackSourcePattern = RegExp(r'^/tracks/[^/]+/source$');
  static final _trackLyricPattern = RegExp(r'^/tracks/[^/]+/lyric$');

  static CacheRule ruleFor(String path, String method) {
    if (method.toUpperCase() != 'GET') return _noStore;
    if (path.startsWith('/auth/')) return _noStore;

    // IF-02 歌单列表 / 推荐：可短时缓存，弱网可降级。
    if (path == '/playlists/recommend') {
      return const CacheRule(ttl: Duration(minutes: 5), allowStale: true);
    }
    // IF-03 歌单详情：可缓存，弱网可降级。
    if (_playlistDetailPattern.hasMatch(path)) {
      return const CacheRule(ttl: Duration(hours: 24), allowStale: true);
    }
    // IF-04 播放地址：按策略短时缓存，地址可能过期，不做过期降级。
    if (_trackSourcePattern.hasMatch(path)) {
      return const CacheRule(ttl: Duration(minutes: 5), allowStale: false);
    }
    // IF-05 歌词：可缓存，离线可读。
    if (_trackLyricPattern.hasMatch(path)) {
      return const CacheRule(ttl: Duration(days: 7), allowStale: true);
    }
    // IF-06 搜索：短时缓存。
    if (path == '/search') {
      return const CacheRule(ttl: Duration(seconds: 60), allowStale: false);
    }
    // IF-07 / IF-08 为写操作，已在上面按方法过滤。
    return _noStore;
  }

  static String cacheKey(RequestOptions options) {
    final query = Map<String, dynamic>.from(options.queryParameters)
      ..removeWhere((_, value) => value == null);
    final keys = query.keys.toList()..sort();
    final queryString = keys.map((key) => '$key=${query[key]}').join('&');
    return '${options.method.toUpperCase()} ${options.path}'
        '${queryString.isEmpty ? '' : '?$queryString'}';
  }
}
