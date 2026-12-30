import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

class ResponseCacheEntry {
  const ResponseCacheEntry({required this.body, required this.expiresAt});

  final String body;
  final int expiresAt;
}

/// 响应缓存存储抽象，由 Dio 缓存拦截器依赖。
abstract class ResponseCacheStore {
  Future<ResponseCacheEntry?> get(String key);
  Future<void> put(String key, String body, int expiresAt);
  Future<void> clear();
}

/// 接口响应缓存表（FR-19）：缓存元数据落 sqflite，由 Dio 缓存拦截器读写。
class ResponseCacheDao implements ResponseCacheStore {
  ResponseCacheDao(this._db);

  final AppDatabase _db;

  @override
  Future<ResponseCacheEntry?> get(String key) async {
    final db = await _db.database;
    final rows = await db.query('response_cache', where: 'cache_key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    return ResponseCacheEntry(
      body: rows.first['body'] as String,
      expiresAt: (rows.first['expires_at'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<void> put(String key, String body, int expiresAt) async {
    final db = await _db.database;
    await db.insert(
      'response_cache',
      {
        'cache_key': key,
        'body': body,
        'expires_at': expiresAt,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> purgeExpired(int nowMs) async {
    final db = await _db.database;
    await db.delete('response_cache', where: 'expires_at < ?', whereArgs: [nowMs]);
  }

  @override
  Future<void> clear() async {
    final db = await _db.database;
    await db.delete('response_cache');
  }

  Future<int> count() async {
    final db = await _db.database;
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM response_cache');
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }
}
