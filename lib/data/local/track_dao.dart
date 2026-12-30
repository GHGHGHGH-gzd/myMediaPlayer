import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../core/constants.dart';
import '../models/library_summaries.dart';
import '../models/track.dart';
import 'app_database.dart';

/// 曲目索引 DAO：本地曲库的批量写入、检索、分组查询（FR-01/02/03/16）。
class TrackDao {
  TrackDao(this._db);

  final AppDatabase _db;

  Future<void> upsertAll(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var start = 0; start < tracks.length; start += AppConstants.dbBatchSize) {
      final chunk = tracks.sublist(start, math.min(start + AppConstants.dbBatchSize, tracks.length));
      await db.transaction((txn) async {
        final batch = txn.batch();
        for (final track in chunk) {
          batch.insert(
            'tracks',
            {...track.toDbMap(), 'updated_at': now},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
    }
  }

  Future<Track?> getTrack(String id) async {
    final db = await _db.database;
    final rows = await db.query('tracks', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Track.fromDbMap(rows.first);
  }

  Future<List<Track>> localTracks() async {
    final db = await _db.database;
    final rows = await db.query(
      'tracks',
      where: 'source = ?',
      whereArgs: [TrackSource.local.name],
      orderBy: 'title COLLATE NOCASE ASC, artist COLLATE NOCASE ASC',
    );
    return rows.map(Track.fromDbMap).toList(growable: false);
  }

  Future<int> countLocalTracks() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM tracks WHERE source = ?",
      [TrackSource.local.name],
    );
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }

  /// 万级曲目本地检索（FR-16）：标题 / 歌手 / 专辑模糊匹配，走索引列排序。
  Future<List<Track>> searchLocalTracks(String keyword, {int limit = 200}) async {
    final db = await _db.database;
    final escaped = _escapeLike(keyword);
    final pattern = '%$escaped%';
    final rows = await db.rawQuery(
      "SELECT * FROM tracks WHERE source = ? AND ("
      "title LIKE ? ESCAPE '\\' OR artist LIKE ? ESCAPE '\\' OR album LIKE ? ESCAPE '\\'"
      ') ORDER BY title COLLATE NOCASE ASC LIMIT ?',
      [TrackSource.local.name, pattern, pattern, pattern, limit],
    );
    return rows.map(Track.fromDbMap).toList(growable: false);
  }

  Future<List<ArtistSummary>> artists() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      "SELECT artist AS name, COUNT(*) AS cnt FROM tracks WHERE source = ? "
      'GROUP BY artist ORDER BY artist COLLATE NOCASE ASC',
      [TrackSource.local.name],
    );
    return rows
        .map((r) => ArtistSummary(
              name: (r['name'] as String?) ?? '',
              trackCount: (r['cnt'] as num?)?.toInt() ?? 0,
            ))
        .toList(growable: false);
  }

  Future<List<AlbumSummary>> albums() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      "SELECT album AS album, artist AS artist, COUNT(*) AS cnt FROM tracks WHERE source = ? "
      'GROUP BY album, artist ORDER BY album COLLATE NOCASE ASC',
      [TrackSource.local.name],
    );
    return rows
        .map((r) => AlbumSummary(
              album: (r['album'] as String?) ?? '',
              artist: (r['artist'] as String?) ?? '',
              trackCount: (r['cnt'] as num?)?.toInt() ?? 0,
            ))
        .toList(growable: false);
  }

  Future<List<Track>> tracksByArtist(String artist) async {
    final db = await _db.database;
    final rows = await db.query(
      'tracks',
      where: 'source = ? AND artist = ?',
      whereArgs: [TrackSource.local.name, artist],
      orderBy: 'album COLLATE NOCASE ASC, title COLLATE NOCASE ASC',
    );
    return rows.map(Track.fromDbMap).toList(growable: false);
  }

  Future<List<Track>> tracksByAlbum(String album, String artist) async {
    final db = await _db.database;
    final rows = await db.query(
      'tracks',
      where: 'source = ? AND album = ? AND artist = ?',
      whereArgs: [TrackSource.local.name, album, artist],
      orderBy: 'title COLLATE NOCASE ASC',
    );
    return rows.map(Track.fromDbMap).toList(growable: false);
  }

  /// 本地索引指纹：id -> (dateModified, sizeBytes)，用于增量更新比对。
  Future<Map<String, (int, int)>> localFingerprints() async {
    final db = await _db.database;
    final rows = await db.query(
      'tracks',
      columns: ['id', 'date_modified', 'size_bytes'],
      where: 'source = ?',
      whereArgs: [TrackSource.local.name],
    );
    return {
      for (final r in rows)
        r['id'] as String: (
          (r['date_modified'] as num?)?.toInt() ?? 0,
          (r['size_bytes'] as num?)?.toInt() ?? 0,
        ),
    };
  }

  Future<void> deleteLocalTracks(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await _db.database;
    const chunkSize = 400;
    for (var start = 0; start < ids.length; start += chunkSize) {
      final chunk = ids.sublist(start, math.min(start + chunkSize, ids.length));
      final placeholders = List.filled(chunk.length, '?').join(',');
      await db.transaction((txn) async {
        await txn.delete('tracks', where: 'source = ? AND id IN ($placeholders)', whereArgs: ['local', ...chunk]);
        await txn.delete('playlist_tracks', where: 'track_id IN ($placeholders)', whereArgs: chunk);
        await txn.delete('favorites', where: 'track_id IN ($placeholders)', whereArgs: chunk);
        await txn.delete('recent_plays', where: 'track_id IN ($placeholders)', whereArgs: chunk);
      });
    }
  }

  /// 按给定顺序返回曲目（用于歌单、队列、收藏等引用还原）。
  Future<List<Track>> tracksByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final db = await _db.database;
    final found = <String, Track>{};
    const chunkSize = 400;
    for (var start = 0; start < ids.length; start += chunkSize) {
      final chunk = ids.sublist(start, math.min(start + chunkSize, ids.length));
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await db.query('tracks', where: 'id IN ($placeholders)', whereArgs: chunk);
      for (final row in rows) {
        final track = Track.fromDbMap(row);
        found[track.id] = track;
      }
    }
    return [
      for (final id in ids)
        if (found[id] != null) found[id]!,
    ];
  }

  static String _escapeLike(String keyword) {
    return keyword
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }
}
