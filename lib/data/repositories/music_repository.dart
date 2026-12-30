import '../local/playlist_dao.dart';
import '../local/track_dao.dart';
import '../models/api_models.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../remote/muse_api.dart';

class PlaylistLoadResult {
  const PlaylistLoadResult(
    this.playlists, {
    this.fromCache = false,
    this.stale = false,
    this.offlineFallback = false,
  });

  final List<Playlist> playlists;
  final bool fromCache;
  final bool stale;

  /// 接口失败时回退到本地已保存的歌单数据。
  final bool offlineFallback;
}

class PlaylistDetailResult {
  const PlaylistDetailResult(
    this.detail, {
    this.fromCache = false,
    this.stale = false,
    this.offlineFallback = false,
  });

  final PlaylistDetail detail;
  final bool fromCache;
  final bool stale;
  final bool offlineFallback;
}

/// 在线歌单 / 搜索数据仓库：网络优先、本地持久化兜底（AC-09 断网可浏览歌单）。
class MusicRepository {
  MusicRepository({
    required MuseApi api,
    required TrackDao trackDao,
    required PlaylistDao playlistDao,
  })  : _api = api,
        _trackDao = trackDao,
        _playlistDao = playlistDao;

  final MuseApi _api;
  final TrackDao _trackDao;
  final PlaylistDao _playlistDao;

  Future<PlaylistLoadResult> loadRecommended({bool forceRefresh = false}) async {
    try {
      final result = await _api.fetchRecommendedPlaylists(forceRefresh: forceRefresh);
      await _playlistDao.saveOnlinePlaylistList(result.data);
      return PlaylistLoadResult(result.data, fromCache: result.fromCache, stale: result.stale);
    } catch (_) {
      final local = await _playlistDao.playlistsBySource(PlaylistSource.online);
      if (local.isNotEmpty) {
        return PlaylistLoadResult(local, fromCache: true, stale: true, offlineFallback: true);
      }
      rethrow;
    }
  }

  Future<PlaylistDetailResult> loadPlaylistDetail(String playlistId, {bool forceRefresh = false}) async {
    try {
      final result = await _api.fetchPlaylistDetail(playlistId, forceRefresh: forceRefresh);
      await _playlistDao.saveOnlinePlaylistDetail(result.data.playlist, result.data.tracks);
      return PlaylistDetailResult(result.data, fromCache: result.fromCache, stale: result.stale);
    } catch (_) {
      final playlist = await _playlistDao.getPlaylist(playlistId);
      if (playlist != null) {
        final tracks = await _playlistDao.playlistTracks(playlistId);
        return PlaylistDetailResult(
          PlaylistDetail(playlist: playlist, tracks: tracks),
          fromCache: true,
          stale: true,
          offlineFallback: true,
        );
      }
      rethrow;
    }
  }

  Future<OnlineSearchResult> searchOnline(String keyword) async {
    final result = await _api.searchOnline(keyword);
    if (result.data.tracks.isNotEmpty) {
      await _trackDao.upsertAll(result.data.tracks);
    }
    return result.data;
  }

  Future<void> ensureTracksStored(List<Track> tracks) => _trackDao.upsertAll(tracks);
}
