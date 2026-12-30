import 'dart:async';
import 'dart:math';

import '../local/behavior_dao.dart';
import '../local/playlist_dao.dart';
import '../local/track_dao.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../remote/muse_api.dart';

/// 用户歌单与行为仓库（FR-14 / FR-15）：本地 SQLite 为事实源，云端同步为 best-effort。
class UserPlaylistRepository {
  UserPlaylistRepository({
    required PlaylistDao playlistDao,
    required BehaviorDao behaviorDao,
    required TrackDao trackDao,
    required MuseApi api,
  })  : _playlistDao = playlistDao,
        _behaviorDao = behaviorDao,
        _trackDao = trackDao,
        _api = api;

  final PlaylistDao _playlistDao;
  final BehaviorDao _behaviorDao;
  final TrackDao _trackDao;
  final MuseApi _api;

  static final Random _random = Random();

  // ---- 自建歌单 ----

  Future<List<Playlist>> userPlaylists() => _playlistDao.playlistsBySource(PlaylistSource.user);

  Future<Playlist> createPlaylist(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = 'user_${now}_${_random.nextInt(0xFFFFFF).toRadixString(16)}';
    final playlist = Playlist(
      id: id,
      name: name.trim(),
      source: PlaylistSource.user,
      updatedAt: now,
    );
    await _playlistDao.createUserPlaylist(playlist);
    _sync(() => _api.createRemotePlaylist(playlistId: id, name: playlist.name));
    return playlist;
  }

  Future<void> renamePlaylist(String playlistId, String name) async {
    final trimmed = name.trim();
    await _playlistDao.renamePlaylist(playlistId, trimmed);
    _sync(() => _api.renameRemotePlaylist(playlistId, trimmed));
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _playlistDao.deletePlaylist(playlistId);
    _sync(() => _api.deleteRemotePlaylist(playlistId));
  }

  Future<List<Track>> playlistTracks(String playlistId) => _playlistDao.playlistTracks(playlistId);

  Future<void> addTracksToPlaylist(String playlistId, List<Track> tracks) async {
    if (tracks.isEmpty) return;
    await _trackDao.upsertAll(tracks);
    await _playlistDao.addTracksToPlaylist(playlistId, [for (final t in tracks) t.id]);
    _sync(() => _api.addRemotePlaylistTracks(playlistId, [for (final t in tracks) t.id]));
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    await _playlistDao.removeTrackFromPlaylist(playlistId, trackId);
    _sync(() => _api.removeRemotePlaylistTrack(playlistId, trackId));
  }

  // ---- 收藏 ----

  Future<List<String>> favoriteIds() => _behaviorDao.favoriteIds();

  Future<List<Track>> favoriteTracks() => _behaviorDao.favoriteTracks();

  Future<void> addFavorite(Track track) async {
    await _trackDao.upsertAll([track]);
    await _behaviorDao.addFavorite(track.id, DateTime.now().millisecondsSinceEpoch);
    _sync(() => _api.favoriteRemote(track.id));
  }

  Future<void> removeFavorite(String trackId) async {
    await _behaviorDao.removeFavorite(trackId);
    _sync(() => _api.unfavoriteRemote(trackId));
  }

  // ---- 最近播放 ----

  Future<List<Track>> recentTracks() => _behaviorDao.recentTracks();

  Future<void> recordRecent(Track track) async {
    await _trackDao.upsertAll([track]);
    await _behaviorDao.upsertRecent(track.id, DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> clearRecent() => _behaviorDao.clearRecent();

  // ---- 搜索历史 ----

  Future<List<String>> searchHistory() => _behaviorDao.searchHistory();

  Future<void> addSearchHistory(String keyword) {
    return _behaviorDao.addSearchHistory(keyword, DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> clearSearchHistory() => _behaviorDao.clearSearchHistory();

  /// 云端同步为 best-effort：失败不阻塞、不回滚本地结果（本地持久化已成功）。
  void _sync(Future<void> Function() action) {
    unawaited(
      Future<void>(() async {
        try {
          await action();
        } catch (_) {
          // 离线或服务端异常时静默失败，后续可重试。
        }
      }),
    );
  }
}
