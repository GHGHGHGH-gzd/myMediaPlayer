import 'package:sqflite/sqflite.dart';

import '../models/track.dart';
import 'app_database.dart';

/// 用户行为 DAO：收藏、最近播放、搜索历史（FR-15）。
class BehaviorDao {
  BehaviorDao(this._db);

  final AppDatabase _db;

  Future<void> addFavorite(String trackId, int createdAt) async {
    final db = await _db.database;
    await db.insert(
      'favorites',
      {'track_id': trackId, 'created_at': createdAt},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> removeFavorite(String trackId) async {
    final db = await _db.database;
    await db.delete('favorites', where: 'track_id = ?', whereArgs: [trackId]);
  }

  Future<List<String>> favoriteIds() async {
    final db = await _db.database;
    final rows = await db.query('favorites', columns: ['track_id'], orderBy: 'created_at DESC');
    return rows.map((r) => r['track_id'] as String).toList(growable: false);
  }

  Future<List<Track>> favoriteTracks() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT t.* FROM favorites f INNER JOIN tracks t ON t.id = f.track_id '
      'ORDER BY f.created_at DESC',
    );
    return rows.map(Track.fromDbMap).toList(growable: false);
  }

  Future<void> upsertRecent(String trackId, int playedAt) async {
    final db = await _db.database;
    await db.insert(
      'recent_plays',
      {'track_id': trackId, 'played_at': playedAt},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    // 仅保留最近 200 条记录。
    await db.rawDelete(
      'DELETE FROM recent_plays WHERE track_id NOT IN '
      '(SELECT track_id FROM recent_plays ORDER BY played_at DESC LIMIT 200)',
    );
  }

  Future<List<Track>> recentTracks({int limit = 100}) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT t.* FROM recent_plays r INNER JOIN tracks t ON t.id = r.track_id '
      'ORDER BY r.played_at DESC LIMIT ?',
      [limit],
    );
    return rows.map(Track.fromDbMap).toList(growable: false);
  }

  Future<void> clearRecent() async {
    final db = await _db.database;
    await db.delete('recent_plays');
  }

  Future<void> addSearchHistory(String keyword, int searchedAt, {int keep = 12}) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.insert(
        'search_history',
        {'keyword': trimmed, 'searched_at': searchedAt},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      final rows = await txn.query(
        'search_history',
        columns: ['keyword'],
        orderBy: 'searched_at DESC',
        limit: keep,
      );
      final keepSet = rows.map((r) => r['keyword'] as String).toSet();
      final all = await txn.query('search_history', columns: ['keyword']);
      for (final row in all) {
        final kw = row['keyword'] as String;
        if (!keepSet.contains(kw)) {
          await txn.delete('search_history', where: 'keyword = ?', whereArgs: [kw]);
        }
      }
    });
  }

  Future<List<String>> searchHistory() async {
    final db = await _db.database;
    final rows = await db.query('search_history', orderBy: 'searched_at DESC');
    return rows.map((r) => r['keyword'] as String).toList(growable: false);
  }

  Future<void> clearSearchHistory() async {
    final db = await _db.database;
    await db.delete('search_history');
  }
}
