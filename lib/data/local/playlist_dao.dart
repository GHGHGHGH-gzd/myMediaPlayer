import 'package:sqflite/sqflite.dart';

import '../models/playlist.dart';
import '../models/track.dart';
import 'app_database.dart';

/// 歌单 DAO：在线歌单缓存与自建歌单 / 歌单曲目关系（表 6-1）。
class PlaylistDao {
  PlaylistDao(this._db);

  final AppDatabase _db;

  Future<void> upsertPlaylists(List<Playlist> playlists) async {
    if (playlists.isEmpty) return;
    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final playlist in playlists) {
        final map = playlist.toDbMap();
        if ((map['updated_at'] as int) <= 0) {
          map['updated_at'] = now;
        }
        batch.insert('playlists', map, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  /// 保存歌单广场列表：用递减的时间戳保留接口返回顺序。
  Future<void> saveOnlinePlaylistList(List<Playlist> playlists) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final ordered = <Playlist>[
      for (var i = 0; i < playlists.length; i++)
        playlists[i].copyWith(updatedAt: now - i),
    ];
    await upsertPlaylists(ordered);
  }

  Future<void> saveOnlinePlaylistDetail(Playlist playlist, List<Track> tracks) async {
    final db = await _db.database;
    final existing = await getPlaylist(playlist.id);
    final saved = playlist.copyWith(
      trackCount: tracks.length,
      updatedAt: existing?.updatedAt ?? playlist.updatedAt,
    );
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final track in tracks) {
        batch.insert('tracks', {...track.toDbMap()}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      batch.insert('playlists', saved.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      batch.delete('playlist_tracks', where: 'playlist_id = ?', whereArgs: [playlist.id]);
      for (var i = 0; i < tracks.length; i++) {
        batch.insert(
          'playlist_tracks',
          {'playlist_id': playlist.id, 'track_id': tracks[i].id, 'position': i},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<Playlist?> getPlaylist(String id) async {
    final db = await _db.database;
    final rows = await db.query('playlists', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return Playlist.fromDbMap(rows.first);
  }

  Future<List<Playlist>> playlistsBySource(PlaylistSource source) async {
    final db = await _db.database;
    final rows = await db.query(
      'playlists',
      where: 'source = ?',
      whereArgs: [source.name],
      orderBy: 'updated_at DESC',
    );
    return rows.map(Playlist.fromDbMap).toList(growable: false);
  }

  Future<void> createUserPlaylist(Playlist playlist) async {
    final db = await _db.database;
    await db.insert('playlists', playlist.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    final db = await _db.database;
    await db.update(
      'playlists',
      {'name': newName, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }

  Future<void> deletePlaylist(String playlistId) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.delete('playlist_tracks', where: 'playlist_id = ?', whereArgs: [playlistId]);
      await txn.delete('playlists', where: 'id = ?', whereArgs: [playlistId]);
    });
  }

  Future<List<String>> playlistTrackIds(String playlistId) async {
    final db = await _db.database;
    final rows = await db.query(
      'playlist_tracks',
      columns: ['track_id'],
      where: 'playlist_id = ?',
      whereArgs: [playlistId],
      orderBy: 'position ASC',
    );
    return rows.map((r) => r['track_id'] as String).toList(growable: false);
  }

  Future<List<Track>> playlistTracks(String playlistId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT t.* FROM playlist_tracks pt INNER JOIN tracks t ON t.id = pt.track_id '
      'WHERE pt.playlist_id = ? ORDER BY pt.position ASC',
      [playlistId],
    );
    return rows.map(Track.fromDbMap).toList(growable: false);
  }

  Future<void> addTracksToPlaylist(String playlistId, List<String> trackIds) async {
    if (trackIds.isEmpty) return;
    final db = await _db.database;
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT MAX(position) AS max_pos FROM playlist_tracks WHERE playlist_id = ?',
        [playlistId],
      );
      var nextPos = ((rows.first['max_pos'] as num?)?.toInt() ?? -1) + 1;
      for (final trackId in trackIds) {
        final inserted = await txn.insert(
          'playlist_tracks',
          {'playlist_id': playlistId, 'track_id': trackId, 'position': nextPos},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (inserted != 0) nextPos++;
      }
      await _refreshCount(txn, playlistId);
    });
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.delete(
        'playlist_tracks',
        where: 'playlist_id = ? AND track_id = ?',
        whereArgs: [playlistId, trackId],
      );
      await _refreshCount(txn, playlistId);
    });
  }

  Future<void> _refreshCount(Transaction txn, String playlistId) async {
    final rows = await txn.rawQuery(
      'SELECT COUNT(*) AS c FROM playlist_tracks WHERE playlist_id = ?',
      [playlistId],
    );
    final count = (rows.first['c'] as num?)?.toInt() ?? 0;
    await txn.update(
      'playlists',
      {'track_count': count, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }
}
