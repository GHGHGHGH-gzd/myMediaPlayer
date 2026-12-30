import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/errors.dart';
import '../../local/response_cache_dao.dart';
import '../cache_policy.dart';
import '../error_mapper.dart';

/// 缓存拦截器（FR-19/FR-20）：按接口策略统一缓存响应，弱网时降级返回过期缓存。
class CacheInterceptor extends Interceptor {
  CacheInterceptor({required ResponseCacheStore store, DateTime Function()? clock})
      : _store = store,
        _clock = clock ?? DateTime.now;

  static const String fromCacheKey = 'fromCache';
  static const String staleKey = 'stale';
  static const String forceRefreshKey = 'forceRefresh';
  static const String _cacheKeyExtra = '_cacheKey';

  final ResponseCacheStore _store;
  final DateTime Function() _clock;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra[forceRefreshKey] == true) {
      handler.next(options);
      return;
    }
    final rule = CachePolicy.ruleFor(options.path, options.method);
    if (rule.ttl == null) {
      handler.next(options);
      return;
    }
    final key = CachePolicy.cacheKey(options);
    options.extra[_cacheKeyExtra] = key;
    try {
      final cached = await _store.get(key);
      final now = _clock().millisecondsSinceEpoch;
      if (cached != null && cached.expiresAt > now) {
        final data = jsonDecode(cached.body);
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: data,
            extra: {...options.extra, fromCacheKey: true, staleKey: false},
          ),
        );
        return;
      }
    } catch (_) {
      // 缓存读写异常不影响正常网络请求。
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) async {
    final options = response.requestOptions;
    final rule = CachePolicy.ruleFor(options.path, options.method);
    final data = response.data;
    final shouldCache = rule.ttl != null &&
        response.statusCode == 200 &&
        response.extra[fromCacheKey] != true &&
        data is Map &&
        data['code'] == 0;
    if (shouldCache) {
      final key = (options.extra[_cacheKeyExtra] as String?) ?? CachePolicy.cacheKey(options);
      final expiresAt = _clock().add(rule.ttl!).millisecondsSinceEpoch;
      try {
        await _store.put(key, jsonEncode(data), expiresAt);
      } catch (_) {
        // 写缓存失败不影响响应返回。
      }
    }
    handler.next(response);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final rule = CachePolicy.ruleFor(options.path, options.method);
    if (rule.ttl != null && rule.allowStale && _canDegrade(err)) {
      final key = (options.extra[_cacheKeyExtra] as String?) ?? CachePolicy.cacheKey(options);
      try {
        final cached = await _store.get(key);
        if (cached != null) {
          final data = jsonDecode(cached.body);
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: data,
              extra: {...options.extra, fromCacheKey: true, staleKey: true},
            ),
          );
          return;
        }
      } catch (_) {
        // 降级失败则继续向上抛出原始错误。
      }
    }
    handler.next(err);
  }

  bool _canDegrade(DioException err) {
    final appError = ErrorMapper.fromDio(err);
    if (appError.type == AppErrorType.network) return true;
    if (appError.type == AppErrorType.business && appError.retryable) return true;
    return false;
  }
}
