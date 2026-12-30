import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/playlist.dart';
import '../data/models/track.dart';
import '../data/repositories/user_playlist_repository.dart';

/// 状态层 ChangeNotifier 之三：用户歌单（自建歌单、收藏、最近播放、搜索历史）。
class UserPlaylistNotifier extends ChangeNotifier {
  UserPlaylistNotifier(this._repository);

  final UserPlaylistRepository _repository;

  List<Playlist> _playlists = const [];
  Set<String> _favoriteIds = const {};
  List<Track> _favorites = const [];
  List<Track> _recent = const [];
  List<String> _searchHistory = const [];
  bool _loaded = false;

  List<Playlist> get playlists => _playlists;
  Set<String> get favoriteIds => _favoriteIds;
  List<Track> get favorites => _favorites;
  List<Track> get recent => _recent;
  List<String> get searchHistory => _searchHistory;
  bool get isLoaded => _loaded;

  bool isFavorite(String trackId) => _favoriteIds.contains(trackId);

  Future<void> load() async {
    _playlists = await _repository.userPlaylists();
    _favoriteIds = (await _repository.favoriteIds()).toSet();
    _favorites = await _repository.favoriteTracks();
    _recent = await _repository.recentTracks();
    _searchHistory = await _repository.searchHistory();
    _loaded = true;
    notifyListeners();
  }

  /// 曲库扫描删除失效曲目后刷新引用数据。
  Future<void> reloadAfterLibraryChange() async {
    _favoriteIds = (await _repository.favoriteIds()).toSet();
    _favorites = await _repository.favoriteTracks();
    _recent = await _repository.recentTracks();
    notifyListeners();
  }

  // ---- 自建歌单 ----

  Future<Playlist?> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final playlist = await _repository.createPlaylist(trimmed);
    _playlists = [playlist, ..._playlists];
    notifyListeners();
    return playlist;
  }

  Future<void> renamePlaylist(String playlistId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await _repository.renamePlaylist(playlistId, trimmed);
    _playlists = [
      for (final p in _playlists)
        if (p.id == playlistId) p.copyWith(name: trimmed) else p,
    ];
    notifyListeners();
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _repository.deletePlaylist(playlistId);
    _playlists = _playlists.where((p) => p.id != playlistId).toList();
    notifyListeners();
  }

  Future<void> addTracksToPlaylist(String playlistId, List<Track> tracks) async {
    if (tracks.isEmpty) return;
    await _repository.addTracksToPlaylist(playlistId, tracks);
    await _refreshPlaylists();
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    await _repository.removeTrackFromPlaylist(playlistId, trackId);
    await _refreshPlaylists();
  }

  Future<void> _refreshPlaylists() async {
    _playlists = await _repository.userPlaylists();
    notifyListeners();
  }

  // ---- 收藏 ----

  Future<void> toggleFavorite(Track track) async {
    if (_favoriteIds.contains(track.id)) {
      _favoriteIds = {..._favoriteIds}..remove(track.id);
      _favorites = _favorites.where((t) => t.id != track.id).toList();
      notifyListeners();
      await _repository.removeFavorite(track.id);
    } else {
      await _repository.addFavorite(track);
      _favoriteIds = {..._favoriteIds, track.id};
      _favorites = [track, ..._favorites.where((t) => t.id != track.id)];
      notifyListeners();
    }
  }

  // ---- 最近播放 ----

  Future<void> recordRecent(Track track) async {
    await _repository.recordRecent(track);
    final updated = [track, ..._recent.where((t) => t.id != track.id)];
    _recent = updated.length > 100 ? updated.sublist(0, 100) : updated;
    notifyListeners();
  }

  Future<void> clearRecent() async {
    await _repository.clearRecent();
    _recent = const [];
    notifyListeners();
  }

  // ---- 搜索历史 ----

  Future<void> addSearchHistory(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    await _repository.addSearchHistory(trimmed);
    _searchHistory = [
      trimmed,
      ..._searchHistory.where((k) => k != trimmed),
    ].take(12).toList();
    notifyListeners();
  }

  Future<void> clearSearchHistory() async {
    await _repository.clearSearchHistory();
    _searchHistory = const [];
    notifyListeners();
  }

  /// 供不依赖 BuildContext 的服务层记录最近播放。
  void recordRecentSilently(Track track) {
    unawaited(
      recordRecent(track).catchError((_) {
        // 记录失败不影响播放主流程。
      }),
    );
  }
}
