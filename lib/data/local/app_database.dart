import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// sqflite 数据库：本地索引、歌单、缓存元数据、用户行为与接口响应缓存（第 6.1 节）。
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? path})
      : _factory = factory ?? databaseFactory,
        _overridePath = path;

  static const String dbFileName = 'museplay.db';
  static const int schemaVersion = 1;

  final DatabaseFactory _factory;
  final String? _overridePath;
  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database {
    final db = _database;
    if (db != null) return Future.value(db);
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    final path = _overridePath ?? p.join(await _factory.getDatabasesPath(), dbFileName);
    final db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
      ),
    );
    _database = db;
    return db;
  }

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE tracks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        artist TEXT NOT NULL DEFAULT '',
        album TEXT NOT NULL DEFAULT '',
        duration_ms INTEGER NOT NULL DEFAULT 0,
        file_path TEXT,
        source TEXT NOT NULL,
        cover_url TEXT,
        media_id INTEGER,
        date_modified INTEGER,
        size_bytes INTEGER,
        updated_at INTEGER
      )
    ''');
    batch.execute('CREATE INDEX idx_tracks_source ON tracks(source)');
    batch.execute('CREATE INDEX idx_tracks_title ON tracks(title COLLATE NOCASE)');
    batch.execute('CREATE INDEX idx_tracks_artist ON tracks(artist COLLATE NOCASE)');
    batch.execute('CREATE INDEX idx_tracks_album ON tracks(album COLLATE NOCASE)');

    batch.execute('''
      CREATE TABLE playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        source TEXT NOT NULL,
        cover_url TEXT,
        description TEXT NOT NULL DEFAULT '',
        track_count INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute('CREATE INDEX idx_playlists_source ON playlists(source)');

    batch.execute('''
      CREATE TABLE playlist_tracks (
        playlist_id TEXT NOT NULL,
        track_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        PRIMARY KEY (playlist_id, track_id)
      )
    ''');
    batch.execute('CREATE INDEX idx_playlist_tracks_order ON playlist_tracks(playlist_id, position)');

    batch.execute('''
      CREATE TABLE cache_entries (
        track_id TEXT PRIMARY KEY,
        cache_path TEXT NOT NULL,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        expire_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      )
    ''');

    batch.execute('''
      CREATE TABLE favorites (
        track_id TEXT PRIMARY KEY,
        created_at INTEGER NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE recent_plays (
        track_id TEXT PRIMARY KEY,
        played_at INTEGER NOT NULL
      )
    ''');
    batch.execute('CREATE INDEX idx_recent_plays_time ON recent_plays(played_at DESC)');

    batch.execute('''
      CREATE TABLE search_history (
        keyword TEXT PRIMARY KEY,
        searched_at INTEGER NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE response_cache (
        cache_key TEXT PRIMARY KEY,
        body TEXT NOT NULL,
        expires_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE kv_store (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await batch.commit(noResult: true);
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    _opening = null;
    if (db != null) await db.close();
  }
}
