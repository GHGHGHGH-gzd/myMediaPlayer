import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:museplay/data/local/app_database.dart';
import 'package:museplay/data/local/behavior_dao.dart';
import 'package:museplay/data/local/kv_store.dart';
import 'package:museplay/data/local/playlist_dao.dart';
import 'package:museplay/data/local/response_cache_dao.dart';
import 'package:museplay/data/local/track_dao.dart';
import 'package:museplay/data/models/playlist.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late AppDatabase database;
  late TrackDao trackDao;
  late PlaylistDao playlistDao;
  late BehaviorDao behaviorDao;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('muse_db_test');
    database = AppDatabase(
      factory: databaseFactoryFfi,
      path: '${tempDir.path}${Platform.pathSeparator}museplay_test.db',
    );
    trackDao = TrackDao(database);
    playlistDao = PlaylistDao(database);
    behaviorDao = BehaviorDao(database);
  });

  tearDown(() async {
    await database.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('TrackDao', () {
    test('本地索引写入、排序、检索、分组与指纹', () async {
      final tracks = [
        localTrack('l1', filePath: '/music/a.mp3').copyWith(
          title: 'Beta',
          artist: '张三',
          album: '专辑A',
          dateModified: 100,
          sizeBytes: 1000,
        ),
        localTrack('l2', filePath: '/music/b.mp3').copyWith(
          title: 'alpha',
          artist: '李四',
          album: '专辑B',
          dateModified: 200,
          sizeBytes: 2000,
        ),
        localTrack('l3', filePath: '/music/c.mp3').copyWith(
          title: '100%纯音乐',
          artist: '张三',
          album: '专辑A',
          dateModified: 300,
          sizeBytes: 3000,
        ),
        onlineTrack('o1'),
      ];
      await trackDao.upsertAll(tracks);

      final locals = await trackDao.localTracks();
      expect(locals.map((t) => t.id).toSet(), {'l1', 'l2', 'l3'});
      expect(locals.map((t) => t.title).toList(), ['100%纯音乐', 'alpha', 'Beta']);
      expect(await trackDao.countLocalTracks(), 3);
      expect((await trackDao.getTrack('o1'))?.isOnline, isTrue);
      expect(await trackDao.getTrack('missing'), isNull);

      // LIKE 通配符转义：'%' 按字面量匹配。
      final percent = await trackDao.searchLocalTracks('100%');
      expect(percent.map((t) => t.id).toList(), ['l3']);
      final alpha = await trackDao.searchLocalTracks('ALPHA');
      expect(alpha.map((t) => t.id).toList(), ['l2']);
      final byArtist = await trackDao.searchLocalTracks('张');
      expect(byArtist.map((t) => t.id).toSet(), {'l1', 'l3'});
      expect(await trackDao.searchLocalTracks('no-such-track'), isEmpty);

      final artists = await trackDao.artists();
      expect(artists.map((a) => a.name).toSet(), {'张三', '李四'});
      expect(artists.firstWhere((a) => a.name == '张三').trackCount, 2);

      final albums = await trackDao.albums();
      expect(albums.length, 2);
      expect(albums.firstWhere((a) => a.album == '专辑A').trackCount, 2);
      expect(albums.firstWhere((a) => a.album == '专辑A').artist, '张三');

      final byArtistTracks = await trackDao.tracksByArtist('张三');
      expect(byArtistTracks.map((t) => t.title).toList(), ['100%纯音乐', 'Beta']);
      final byAlbumTracks = await trackDao.tracksByAlbum('专辑A', '张三');
      expect(byAlbumTracks.map((t) => t.id).toList(), ['l3', 'l1']);
      expect(await trackDao.tracksByArtist('无此歌手'), isEmpty);

      final fingerprints = await trackDao.localFingerprints();
      expect(fingerprints.keys.toSet(), {'l1', 'l2', 'l3'});
      expect(fingerprints['l1'], (100, 1000));
      expect(fingerprints['l3'], (300, 3000));

      // 重复写入按主键覆盖（增量更新场景）。
      await trackDao.upsertAll([tracks[0].copyWith(title: 'Beta 修复版', dateModified: 400)]);
      expect((await trackDao.getTrack('l1'))?.title, 'Beta 修复版');
      expect(await trackDao.countLocalTracks(), 3);

      final byIds = await trackDao.tracksByIds(['l2', 'o1', 'missing', 'l1']);
      expect(byIds.map((t) => t.id).toList(), ['l2', 'o1', 'l1']);
      expect(await trackDao.tracksByIds(const []), isEmpty);
    });

    test('删除本地曲目级联清理歌单关系、收藏与最近播放', () async {
      await trackDao.upsertAll([localTrack('l1'), localTrack('l2')]);
      await playlistDao.createUserPlaylist(
        Playlist(id: 'u1', name: '我的歌单', source: PlaylistSource.user, updatedAt: 1),
      );
      await playlistDao.addTracksToPlaylist('u1', ['l1', 'l2']);
      await behaviorDao.addFavorite('l1', 100);
      await behaviorDao.upsertRecent('l1', 100);

      await trackDao.deleteLocalTracks(['l1']);

      expect(await trackDao.getTrack('l1'), isNull);
      expect(await trackDao.countLocalTracks(), 1);
      final remaining = await playlistDao.playlistTracks('u1');
      expect(remaining.map((t) => t.id).toList(), ['l2']);
      expect(await playlistDao.playlistTrackIds('u1'), ['l2']);
      expect(await behaviorDao.favoriteIds(), isEmpty);
      expect(await behaviorDao.recentTracks(), isEmpty);
    });
  });

  group('PlaylistDao', () {
    test('在线歌单列表顺序与详情曲目保存', () async {
      final p1 = Playlist(id: 'pl_a', name: 'A', source: PlaylistSource.online);
      final p2 = Playlist(id: 'pl_b', name: 'B', source: PlaylistSource.online);
      await playlistDao.saveOnlinePlaylistList([p1, p2]);

      final online = await playlistDao.playlistsBySource(PlaylistSource.online);
      expect(online.map((p) => p.id).toList(), ['pl_a', 'pl_b']);

      final tracks = [onlineTrack('t1'), onlineTrack('t2'), onlineTrack('t3')];
      await playlistDao.saveOnlinePlaylistDetail(p1, tracks);
      final saved = await playlistDao.getPlaylist('pl_a');
      expect(saved?.trackCount, 3);
      expect((await playlistDao.playlistTracks('pl_a')).map((t) => t.id).toList(), ['t1', 't2', 't3']);
      expect((await trackDao.getTrack('t2'))?.isOnline, isTrue);
    });

    test('自建歌单增删改与曲目去重计数', () async {
      await trackDao.upsertAll([onlineTrack('t1'), onlineTrack('t2'), onlineTrack('t3')]);
      await playlistDao.createUserPlaylist(
        Playlist(id: 'u1', name: '原本', source: PlaylistSource.user, updatedAt: 1),
      );

      await playlistDao.addTracksToPlaylist('u1', ['t1', 't2']);
      await playlistDao.addTracksToPlaylist('u1', ['t2', 't3']);
      expect((await playlistDao.playlistTracks('u1')).map((t) => t.id).toList(), ['t1', 't2', 't3']);
      expect((await playlistDao.getPlaylist('u1'))?.trackCount, 3);

      await playlistDao.renamePlaylist('u1', '新名字');
      expect((await playlistDao.getPlaylist('u1'))?.name, '新名字');

      await playlistDao.removeTrackFromPlaylist('u1', 't2');
      expect((await playlistDao.playlistTracks('u1')).map((t) => t.id).toList(), ['t1', 't3']);
      expect((await playlistDao.getPlaylist('u1'))?.trackCount, 2);

      final user = await playlistDao.playlistsBySource(PlaylistSource.user);
      expect(user.map((p) => p.id).toList(), ['u1']);

      await playlistDao.deletePlaylist('u1');
      expect(await playlistDao.getPlaylist('u1'), isNull);
      expect(await playlistDao.playlistTrackIds('u1'), isEmpty);
    });
  });

  group('BehaviorDao', () {
    test('收藏、最近播放与搜索历史', () async {
      await trackDao.upsertAll([onlineTrack('a'), onlineTrack('b')]);

      await behaviorDao.addFavorite('a', 100);
      await behaviorDao.addFavorite('b', 200);
      expect(await behaviorDao.favoriteIds(), ['b', 'a']);
      expect((await behaviorDao.favoriteTracks()).map((t) => t.id).toList(), ['b', 'a']);
      await behaviorDao.removeFavorite('b');
      expect(await behaviorDao.favoriteIds(), ['a']);

      await behaviorDao.upsertRecent('a', 100);
      await behaviorDao.upsertRecent('b', 200);
      await behaviorDao.upsertRecent('a', 300);
      expect((await behaviorDao.recentTracks()).map((t) => t.id).toList(), ['a', 'b']);
      expect((await behaviorDao.recentTracks(limit: 1)).map((t) => t.id).toList(), ['a']);
      await behaviorDao.clearRecent();
      expect(await behaviorDao.recentTracks(), isEmpty);

      for (var i = 0; i < 15; i++) {
        await behaviorDao.addSearchHistory('关键词$i', i);
      }
      final history = await behaviorDao.searchHistory();
      expect(history.length, 12);
      expect(history.first, '关键词14');
      await behaviorDao.addSearchHistory('关键词5', 1000);
      expect((await behaviorDao.searchHistory()).first, '关键词5');
      await behaviorDao.clearSearchHistory();
      expect(await behaviorDao.searchHistory(), isEmpty);
    });
  });

  group('ResponseCacheDao 与 KeyValueStore', () {
    test('响应缓存元数据可查可清与过期清理', () async {
      final dao = ResponseCacheDao(database);
      await dao.put('GET /a', '{"code":0}', 2000);
      await dao.put('GET /b', '{"code":0}', 500);
      expect(await dao.count(), 2);

      final entry = await dao.get('GET /a');
      expect(entry?.body, '{"code":0}');
      expect(entry?.expiresAt, 2000);

      await dao.purgeExpired(1000);
      expect(await dao.count(), 1);
      expect(await dao.get('GET /b'), isNull);

      await dao.clear();
      expect(await dao.count(), 0);
    });

    test('KV 存储读写与删除', () async {
      final kv = KeyValueStore(database);
      expect(await kv.getString('missing'), isNull);
      expect(await kv.getInt('missing'), isNull);
      expect(await kv.getBool('missing'), isNull);

      await kv.setString('s', 'v');
      expect(await kv.getString('s'), 'v');

      await kv.setJson('j', {'a': 1});
      expect((await kv.getJson('j'))?['a'], 1);

      await kv.setInt('i', 42);
      expect(await kv.getInt('i'), 42);

      await kv.setBool('b', true);
      expect(await kv.getBool('b'), isTrue);

      await kv.remove('s');
      expect(await kv.getString('s'), isNull);

      await kv.setString('bad', '{oops');
      expect(await kv.getJson('bad'), isNull);
    });
  });
}
