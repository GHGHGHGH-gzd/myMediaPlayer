import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/theme.dart';
import '../../data/models/playlist.dart';
import '../../data/remote/error_mapper.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/playlist_card.dart';
import 'playlist_detail_page.dart';

/// 发现页 / 歌单广场（IF-02）：在线推荐歌单，离线回退到本地缓存并给出提示。
class PlaylistSquarePage extends StatefulWidget {
  const PlaylistSquarePage({super.key});

  @override
  State<PlaylistSquarePage> createState() => _PlaylistSquarePageState();
}

class _PlaylistSquarePageState extends State<PlaylistSquarePage> {
  List<Playlist>? _playlists;
  bool _loading = false;
  String? _error;
  bool _offline = false;
  bool _stale = false;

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
          .loadRecommended(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _playlists = result.playlists;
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
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('发现', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
                      Text(
                        '精选歌单，离线也能浏览',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '刷新歌单',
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
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final playlists = _playlists;
    if (playlists == null) {
      if (_error != null && !_loading) {
        return ErrorRetryView(message: _error!, onRetry: () => _load(forceRefresh: true));
      }
      return const LoadingView(label: '正在加载歌单…');
    }
    final String? notice;
    if (_offline) {
      notice = '当前展示的是本地缓存的歌单，网络恢复后可下拉刷新';
    } else if (_stale) {
      notice = '网络异常，当前展示的是缓存数据，下拉可尝试刷新';
    } else {
      notice = null;
    }
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (notice != null)
            SliverToBoxAdapter(
              child: DataNoticeBanner(
                message: notice,
                icon: Icons.cloud_off_rounded,
                margin: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              ),
            ),
          if (playlists.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.queue_music_outlined,
                title: '暂无推荐歌单',
                message: '下拉刷新，或稍后再来看看',
                actionLabel: '刷新',
                onAction: () => _load(forceRefresh: true),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.72,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final playlist = playlists[index];
                    return PlaylistCard(
                      playlist: playlist,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PlaylistDetailPage(playlist: playlist),
                        ),
                      ),
                    );
                  },
                  childCount: playlists.length,
                  addAutomaticKeepAlives: false,
                ),
              ),
            ),
          if (_error != null)
            SliverToBoxAdapter(
              child: ErrorRetryView(
                compact: true,
                message: _error!,
                onRetry: () => _load(forceRefresh: true),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }
}
