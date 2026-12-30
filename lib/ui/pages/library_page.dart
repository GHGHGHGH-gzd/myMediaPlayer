import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models/library_summaries.dart';
import '../../data/models/track.dart';
import '../../data/remote/error_mapper.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/alphabet_index_bar.dart';
import '../widgets/cover_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/feedback.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/permission_guide_view.dart';
import '../widgets/track_tile.dart';
import 'album_detail_page.dart';
import 'artist_detail_page.dart';

typedef _TrackGroup = ({String letter, int startIndex, List<Track> tracks});

/// 曲库首页（FR-01/02/03）：本地索引优先展示，后台增量同步不阻塞首屏。
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  static const double _groupHeaderHeight = 34;

  final ScrollController _songController = ScrollController();

  bool _initializing = true;
  bool _permissionDenied = false;
  bool _scanning = false;
  String? _error;
  int? _lastScanAt;
  List<Track> _tracks = const [];
  List<_TrackGroup> _groups = const [];
  List<ArtistSummary> _artists = const [];
  List<AlbumSummary> _albums = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  @override
  void dispose() {
    _songController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    if (!mounted) return;
    if (!_initializing || _error != null) {
      setState(() {
        _initializing = true;
        _error = null;
      });
    }
    final deps = context.read<AppDependencies>();
    try {
      final (tracks, artists, albums, lastScanAt, granted) = await (
        deps.trackDao.localTracks(),
        deps.trackDao.artists(),
        deps.trackDao.albums(),
        deps.librarySyncService.lastScanAt(),
        deps.mediaGateway.checkAudioPermission(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _permissionDenied = !granted;
        _lastScanAt = lastScanAt;
        _artists = artists;
        _albums = albums;
        _rebuildGroups(tracks);
      });
      // 首屏渲染完成后再在后台做增量同步，不阻塞本地索引展示。
      if (granted) {
        unawaited(_scan(requestPermission: false, silent: true));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error = ErrorMapper.messageOf(error);
      });
    }
  }

  void _rebuildGroups(List<Track> tracks) {
    final buckets = <String, List<Track>>{};
    for (final track in tracks) {
      buckets.putIfAbsent(groupLetterOf(track.title), () => []).add(track);
    }
    final letters = buckets.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });
    final ordered = <Track>[];
    final groups = <_TrackGroup>[];
    for (final letter in letters) {
      final list = buckets[letter]!;
      final start = ordered.length;
      ordered.addAll(list);
      groups.add((letter: letter, startIndex: start, tracks: list));
    }
    _tracks = ordered;
    _groups = groups;
  }

  Future<void> _reloadIndex() async {
    final deps = context.read<AppDependencies>();
    final (tracks, artists, albums, lastScanAt) = await (
      deps.trackDao.localTracks(),
      deps.trackDao.artists(),
      deps.trackDao.albums(),
      deps.librarySyncService.lastScanAt(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _artists = artists;
      _albums = albums;
      _lastScanAt = lastScanAt;
      _rebuildGroups(tracks);
    });
  }

  Future<void> _scan({required bool requestPermission, bool silent = false}) async {
    if (_scanning) return;
    final deps = context.read<AppDependencies>();
    final userPlaylist = context.read<UserPlaylistNotifier>();
    setState(() => _scanning = true);
    try {
      final result = await deps.librarySyncService.scan(requestPermission: requestPermission);
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _permissionDenied = result.permissionDenied;
      });
      if (result.permissionDenied) {
        if (!silent) showAppSnack(context, '未获得音频访问权限，无法扫描本地音乐');
        return;
      }
      final changed = result.added > 0 || result.updated > 0 || result.removed > 0;
      if (changed) {
        await _reloadIndex();
        await userPlaylist.reloadAfterLibraryChange();
        if (!mounted) return;
        if (silent) {
          debugPrint(
            '[MusePlay] background library sync: +${result.added} ~${result.updated} -${result.removed}',
          );
        } else {
          showAppSnack(
            context,
            '扫描完成：新增 ${result.added} 首，更新 ${result.updated} 首，移除 ${result.removed} 首',
          );
        }
      } else {
        final lastScanAt = await deps.librarySyncService.lastScanAt();
        if (!mounted) return;
        setState(() => _lastScanAt = lastScanAt);
        if (!silent) showAppSnack(context, '曲库已是最新');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _scanning = false);
      if (!silent) showAppSnack(context, ErrorMapper.messageOf(error));
    }
  }

  Future<void> _requestPermission() async {
    final deps = context.read<AppDependencies>();
    final granted = await deps.mediaGateway.requestAudioPermission();
    if (!mounted) return;
    if (granted) {
      setState(() => _permissionDenied = false);
      await _scan(requestPermission: false);
    } else {
      showAppSnack(context, '未获得授权，可前往系统设置手动开启音频访问权限');
    }
  }

  void _jumpToLetter(String letter) {
    if (!_songController.hasClients) return;
    var offset = 0.0;
    for (final group in _groups) {
      if (group.letter == letter) break;
      offset += _groupHeaderHeight + group.tracks.length * TrackTile.height;
    }
    final target = offset.clamp(0.0, _songController.position.maxScrollExtent).toDouble();
    _songController.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    final summary = _tracks.isEmpty
        ? '本地曲库'
        : _lastScanAt == null
            ? '共 ${_tracks.length} 首'
            : '共 ${_tracks.length} 首 · 上次扫描 ${formatDateTime(_lastScanAt)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('曲库', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '扫描本地音乐',
            onPressed: _initializing || _scanning ? null : () => _scan(requestPermission: true),
            icon: _scanning
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_initializing) return const LoadingView(label: '正在加载本地曲库…');
    if (_error != null) return ErrorRetryView(message: _error!, onRetry: _initialize);
    if (_tracks.isEmpty && _permissionDenied) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: PermissionGuideView(
          onRequestPermission: _requestPermission,
          onOpenSettings: () => context.read<AppDependencies>().mediaGateway.openAppSettings(),
        ),
      );
    }
    if (_tracks.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _scan(requestPermission: true),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: EmptyState(
                icon: Icons.library_music_outlined,
                title: '还没有本地音乐',
                message: '点击下方按钮扫描设备中的音频文件，或下拉刷新重新扫描',
                actionLabel: '扫描本地音乐',
                onAction: () => _scan(requestPermission: true),
              ),
            ),
          ),
        ),
      );
    }
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          if (_permissionDenied)
            const DataNoticeBanner(
              message: '未获得音频访问权限，当前展示的是上次扫描的本地索引',
              icon: Icons.lock_outline_rounded,
              margin: EdgeInsets.fromLTRB(16, 2, 16, 0),
            ),
          const TabBar(
            tabs: [Tab(text: '歌曲'), Tab(text: '歌手'), Tab(text: '专辑')],
          ),
          Expanded(
            child: TabBarView(
              children: [_buildSongsTab(), _buildArtistsTab(), _buildAlbumsTab()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSongsTab() {
    final letters = [for (final group in _groups) group.letter];
    final tracks = _tracks;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 22),
          child: CustomScrollView(
            controller: _songController,
            slivers: [
              for (final group in _groups) ...[
                SliverToBoxAdapter(child: _buildGroupHeader(group.letter, group.tracks.length)),
                SliverFixedExtentList(
                  itemExtent: TrackTile.height,
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final track = group.tracks[index];
                      final trackIndex = group.startIndex + index;
                      return TrackTile(
                        track: track,
                        onTap: () => context
                            .read<PlaybackCoordinator>()
                            .playTracks(tracks, startIndex: trackIndex),
                      );
                    },
                    childCount: group.tracks.length,
                    addAutomaticKeepAlives: false,
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          ),
        ),
        Positioned(
          right: 2,
          top: 0,
          bottom: 0,
          child: Center(
            child: AlphabetIndexBar(letters: letters, onSelected: _jumpToLetter),
          ),
        ),
      ],
    );
  }

  Widget _buildGroupHeader(String letter, int count) {
    return SizedBox(
      height: _groupHeaderHeight,
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              Text(
                letter,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count 首',
                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArtistsTab() {
    return ListView.builder(
      itemExtent: 60,
      itemCount: _artists.length,
      itemBuilder: (context, index) {
        final artist = _artists[index];
        final name = artist.name.trim().isEmpty ? '未知歌手' : artist.name;
        return ListTile(
          leading: CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.surfaceHigh,
            child: Text(
              name.substring(0, 1),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.primary),
            ),
          ),
          title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
          subtitle: Text(
            '${artist.trackCount} 首',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => ArtistDetailPage(artist: artist.name)),
          ),
        );
      },
    );
  }

  Widget _buildAlbumsTab() {
    return ListView.builder(
      itemExtent: 68,
      itemCount: _albums.length,
      itemBuilder: (context, index) {
        final summary = _albums[index];
        final album = summary.album.trim().isEmpty ? '未知专辑' : summary.album;
        final artist = summary.artist.trim().isEmpty ? '未知歌手' : summary.artist;
        return ListTile(
          leading: CoverArt(seedText: summary.album, size: 48, radius: 10),
          title: Text(album, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
          subtitle: Text(
            '$artist · ${summary.trackCount} 首',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AlbumDetailPage(album: summary.album, artist: summary.artist),
            ),
          ),
        );
      },
    );
  }
}
