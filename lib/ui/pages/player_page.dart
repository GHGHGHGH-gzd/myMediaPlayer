import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/playback_state_notifier.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/cover_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/lyric_view.dart';
import '../widgets/player_controls.dart';
import '../widgets/player_progress_bar.dart';
import 'lyrics_page.dart';
import 'queue_sheet.dart';

/// 播放页：大封面、曲目信息、进度与播控、歌词预览，入口到歌词页与播放队列抽屉。
class PlayerPage extends StatelessWidget {
  const PlayerPage({super.key});

  void _openLyrics(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LyricsPage()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2A1B4D), AppColors.background, Color(0xFF120E22)],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '收起',
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Expanded(
                      child: Text(
                        '正在播放',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      tooltip: '歌词',
                      icon: const Icon(Icons.lyrics_outlined),
                      onPressed: () => _openLyrics(context),
                    ),
                    IconButton(
                      tooltip: '播放队列',
                      icon: const Icon(Icons.queue_music_rounded),
                      onPressed: () => showQueueSheet(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Selector<PlaybackStateNotifier, ({Track? track, String? error})>(
                  selector: (_, s) => (track: s.currentTrack, error: s.errorMessage),
                  shouldRebuild: (a, b) => a.track != b.track || a.error != b.error,
                  builder: (context, data, _) {
                    final track = data.track;
                    if (track == null) {
                      return const EmptyState(
                        icon: Icons.music_note_outlined,
                        title: '还没有播放的歌曲',
                        message: '去曲库或歌单里选一首喜欢的歌开始播放吧',
                      );
                    }
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final side = math
                            .min(constraints.maxWidth - 72, constraints.maxHeight * 0.66)
                            .clamp(120.0, 320.0)
                            .toDouble();
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            children: [
                              const Spacer(),
                              Container(
                                width: side,
                                height: side,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(26),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(alpha: 0.28),
                                      blurRadius: 40,
                                      offset: const Offset(0, 18),
                                      spreadRadius: -6,
                                    ),
                                  ],
                                ),
                                child: CoverArt(
                                  imageUrl: track.coverUrl,
                                  expand: true,
                                  radius: 26,
                                  seedText: track.id,
                                  iconSize: 84,
                                ),
                              ),
                              const Spacer(),
                              if (data.error != null) _PlayerErrorBar(message: data.error!),
                              _TrackInfo(track: track),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PlayerProgressBar(),
                    const SizedBox(height: 4),
                    const PlayerControls(),
                    const SizedBox(height: 2),
                    LyricPreview(onTap: () => _openLyrics(context)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackInfo extends StatelessWidget {
  const _TrackInfo({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.title.isEmpty ? '未知曲目' : track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                track.displayArtist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        Selector<UserPlaylistNotifier, bool>(
          selector: (_, u) => u.isFavorite(track.id),
          builder: (context, fav, _) => IconButton(
            tooltip: fav ? '取消收藏' : '收藏',
            icon: Icon(
              fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: 26,
              color: fav ? AppColors.secondary : AppColors.textSecondary,
            ),
            onPressed: () => context.read<UserPlaylistNotifier>().toggleFavorite(track),
          ),
        ),
      ],
    );
  }
}

class _PlayerErrorBar extends StatelessWidget {
  const _PlayerErrorBar({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
            ),
          ),
          TextButton(
            onPressed: () => context.read<PlaybackCoordinator>().play(),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
