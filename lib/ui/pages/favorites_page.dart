import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/empty_state.dart';
import '../widgets/track_tile.dart';

/// 我喜欢的音乐：展示全部收藏曲目，支持播放全部（FR-15 多页面一致）。
class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('我喜欢的音乐')),
      body: Selector<UserPlaylistNotifier, List<Track>>(
        selector: (_, u) => u.favorites,
        builder: (context, tracks, _) {
          if (tracks.isEmpty) {
            return const EmptyState(
              icon: Icons.favorite_border_rounded,
              title: '还没有喜欢的歌曲',
              message: '点击曲目右侧的爱心，喜欢的歌会出现在这里',
            );
          }
          final coordinator = context.read<PlaybackCoordinator>();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '共 ${tracks.length} 首',
                        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => coordinator.playTracks(tracks),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('播放全部'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemExtent: TrackTile.height,
                  itemCount: tracks.length,
                  itemBuilder: (context, index) => TrackTile(
                    track: tracks[index],
                    onTap: () => coordinator.playTracks(tracks, startIndex: index),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
