import 'package:sqflite/sqflite.dart';

import '../models/cache_entry.dart';
import 'app_database.dart';

/// 缓存元数据 DAO（FR-19）：支持容量查看与清理。
class CacheDao {
  CacheDao(this._db);

  final AppDatabase _db;

  Future<void> upsert(CacheEntry entry) async {
    final db = await _db.database;
    await db.insert('cache_entries', entry.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<CacheEntry?> get(String trackId) async {
    final db = await _db.database;
    final rows = await db.query('cache_entries', where: 'track_id = ?', whereArgs: [trackId], limit: 1);
    if (rows.isEmpty) return null;
    return CacheEntry.fromDbMap(rows.first);
  }

  Future<List<CacheEntry>> all() async {
    final db = await _db.database;
    final rows = await db.query('cache_entries', orderBy: 'updated_at DESC');
    return rows.map(CacheEntry.fromDbMap).toList(growable: false);
  }

  Future<void> delete(String trackId) async {
    final db = await _db.database;
    await db.delete('cache_entries', where: 'track_id = ?', whereArgs: [trackId]);
  }

  Future<void> clear() async {
    final db = await _db.database;
    await db.delete('cache_entries');
  }

  Future<int> totalBytes() async {
    final db = await _db.database;
    final rows = await db.rawQuery('SELECT COALESCE(SUM(size_bytes), 0) AS total FROM cache_entries');
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }
}
