import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// KV 存储抽象，便于测试与替换实现。
abstract class KeyValueStorage {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
  Future<Map<String, dynamic>?> getJson(String key);
  Future<void> setJson(String key, Object value);
  Future<int?> getInt(String key);
  Future<void> setInt(String key, int value);
  Future<bool?> getBool(String key);
  Future<void> setBool(String key, bool value);
}

/// 轻量 KV 存储：鉴权令牌、播放队列快照、应用设置等（应用私有数据库）。
class KeyValueStore implements KeyValueStorage {
  KeyValueStore(this._db);

  final AppDatabase _db;

  @override
  Future<String?> getString(String key) async {
    final db = await _db.database;
    final rows = await db.query('kv_store', columns: ['value'], where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  @override
  Future<void> setString(String key, String value) async {
    final db = await _db.database;
    await db.insert(
      'kv_store',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> remove(String key) async {
    final db = await _db.database;
    await db.delete('kv_store', where: 'key = ?', whereArgs: [key]);
  }

  @override
  Future<Map<String, dynamic>?> getJson(String key) async {
    final raw = await getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // 损坏的数据直接忽略，调用方回退到默认值。
    }
    return null;
  }

  @override
  Future<void> setJson(String key, Object value) async {
    await setString(key, jsonEncode(value));
  }

  @override
  Future<int?> getInt(String key) async {
    final raw = await getString(key);
    if (raw == null) return null;
    return int.tryParse(raw);
  }

  @override
  Future<void> setInt(String key, int value) => setString(key, '$value');

  @override
  Future<bool?> getBool(String key) async {
    final raw = await getString(key);
    if (raw == null) return null;
    return raw == 'true';
  }

  @override
  Future<void> setBool(String key, bool value) => setString(key, '$value');
}
