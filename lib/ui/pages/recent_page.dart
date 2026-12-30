import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/feedback.dart';
import '../widgets/track_tile.dart';

/// 最近播放：按最近播放时间倒序展示，最多保留 100 首（FR-15）。
class RecentPage extends StatelessWidget {
  const RecentPage({super.key});

  Future<void> _clear(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '清空最近播放',
      content: '确定清空最近播放记录吗？',
      confirmText: '清空',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<UserPlaylistNotifier>().clearRecent();
    if (!context.mounted) return;
    showAppSnack(context, '已清空最近播放');
  }

  @override
  Widget build(BuildContext context) {
    return Selector<UserPlaylistNotifier, List<Track>>(
      selector: (_, u) => u.recent,
      builder: (context, tracks, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('最近播放'),
            actions: [
              if (tracks.isNotEmpty)
                TextButton(
                  onPressed: () => _clear(context),
                  child: const Text('清空', style: TextStyle(color: AppColors.textSecondary)),
                ),
            ],
          ),
          body: tracks.isEmpty
              ? const EmptyState(
                  icon: Icons.history_rounded,
                  title: '还没有播放记录',
                  message: '播放过的歌曲会记录在这里，最多保留 100 首',
                )
              : ListView.builder(
                  itemExtent: TrackTile.height,
                  itemCount: tracks.length,
                  itemBuilder: (context, index) => TrackTile(
                    track: tracks[index],
                    onTap: () => context
                        .read<PlaybackCoordinator>()
                        .playTracks(tracks, startIndex: index),
                  ),
                ),
        );
      },
    );
  }
}
