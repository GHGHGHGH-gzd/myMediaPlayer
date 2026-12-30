import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/theme.dart';
import '../../data/models/api_models.dart';
import '../../data/models/playlist.dart';
import '../../data/remote/error_mapper.dart';
import '../../services/audio/playback_coordinator.dart';
import '../widgets/cover_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/track_tile.dart';

/// 歌单详情（IF-03）：展示歌单信息与曲目列表，点击曲目以该歌单为上下文播放（FR-05）。
class PlaylistDetailPage extends StatefulWidget {
  const PlaylistDetailPage({super.key, required this.playlist});

  final Playlist playlist;

  @override
  State<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends State<PlaylistDetailPage> {
  PlaylistDetail? _detail;
  bool _loading = false;
  String? _error;
  bool _offline = false;
  bool _stale = false;

  Playlist get _playlist => _detail?.playlist ?? widget.playlist;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await context
          .read<AppDependencies>()
          .musicRepository
          .loadPlaylistDetail(widget.playlist.id, forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _detail = result.detail;
        _offline = result.offlineFallback;
        _stale = result.stale;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ErrorMapper.messageOf(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : () => _load(forceRefresh: true),
            icon: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final detail = _detail;
    if (detail == null) {
      if (_error != null && !_loading) {
        return ErrorRetryView(message: _error!, onRetry: () => _load(forceRefresh: true));
      }
      return const LoadingView(label: '正在加载歌单…');
    }
    final playlist = detail.playlist;
    final tracks = detail.tracks;
    final coordinator = context.read<PlaybackCoordinator>();
    final String? notice;
    if (_offline) {
      notice = '离线模式：当前展示的是本地缓存的歌单内容';
    } else if (_stale) {
      notice = '网络异常，当前展示的是缓存内容，可下拉刷新重试';
    } else {
      notice = null;
    }
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _PlaylistHeader(
              playlist: playlist,
              trackCount: tracks.length,
              onPlayAll: tracks.isEmpty ? null : () => coordinator.playTracks(tracks, startIndex: 0),
            ),
          ),
          if (notice != null)
            SliverToBoxAdapter(
              child: DataNoticeBanner(message: notice, icon: Icons.cloud_off_rounded),
            ),
          if (_error != null)
            SliverToBoxAdapter(
              child: ErrorRetryView(
                compact: true,
                message: _error!,
                onRetry: () => _load(forceRefresh: true),
              ),
            ),
          if (tracks.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: 36),
                child: EmptyState(icon: Icons.music_off_outlined, title: '歌单里还没有曲目'),
              ),
            )
          else
            SliverFixedExtentList(
              itemExtent: TrackTile.height,
              delegate: SliverChildBuilderDelegate(
                (context, index) => TrackTile(
                  track: tracks[index],
                  onTap: () => coordinator.playTracks(tracks, startIndex: index),
                ),
                childCount: tracks.length,
                addAutomaticKeepAlives: false,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _PlaylistHeader extends StatelessWidget {
  const _PlaylistHeader({
    required this.playlist,
    required this.trackCount,
    required this.onPlayAll,
  });

  final Playlist playlist;
  final int trackCount;
  final VoidCallback? onPlayAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Hero(
                tag: 'playlist-cover-${playlist.id}',
                child: CoverArt(
                  imageUrl: playlist.coverUrl,
                  size: 112,
                  radius: 18,
                  seedText: playlist.id,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$trackCount 首歌曲',
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                    if (playlist.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        playlist.description.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onPlayAll,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('播放全部'),
            ),
          ),
        ],
      ),
    );
  }
}
