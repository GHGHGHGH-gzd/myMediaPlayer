import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/play_queue_notifier.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/feedback.dart';
import '../widgets/player_controls.dart';

/// 打开播放队列抽屉。
Future<void> showQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const QueueSheet(),
  );
}

/// 播放队列抽屉：当前项高亮、点击跳转、移出队列、切换模式与清空队列。
class QueueSheet extends StatelessWidget {
  const QueueSheet({super.key});

  Future<void> _clearQueue(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '清空播放队列',
      content: '将停止当前播放并移除队列中的全部曲目。',
      confirmText: '清空',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<PlaybackCoordinator>().clearQueue();
    if (!context.mounted) return;
    showAppSnack(context, '播放队列已清空');
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.68;
    return SizedBox(
      height: height,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
              child: Selector<PlayQueueNotifier, ({int count, PlayMode mode})>(
                selector: (_, q) => (count: q.items.length, mode: q.mode),
                builder: (context, data, _) => Row(
                  children: [
                    const Text('播放队列', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 6),
                    Text(
                      '(${data.count})',
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        final next = PlayerControls.nextMode(data.mode);
                        await context.read<PlaybackCoordinator>().setMode(next);
                        if (context.mounted) showAppSnack(context, '已切换为${next.label}');
                      },
                      icon: Icon(PlayerControls.modeIcon(data.mode), size: 18),
                      label: Text(data.mode.label, style: const TextStyle(fontSize: 12)),
                    ),
                    TextButton(
                      onPressed: data.count == 0 ? null : () => _clearQueue(context),
                      child: const Text('清空', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Selector<PlayQueueNotifier, ({List<Track> items, int index})>(
                selector: (_, q) => (items: q.items, index: q.currentIndex),
                shouldRebuild: (a, b) => a.items != b.items || a.index != b.index,
                builder: (context, data, _) {
                  if (data.items.isEmpty) {
                    return const EmptyState(
                      icon: Icons.queue_music_rounded,
                      title: '播放队列为空',
                      message: '在曲库或歌单中点击歌曲即可开始播放',
                    );
                  }
                  final coordinator = context.read<PlaybackCoordinator>();
                  return ListView.builder(
                    itemCount: data.items.length,
                    itemBuilder: (context, i) {
                      final track = data.items[i];
                      final isCurrent = i == data.index;
                      return ListTile(
                        dense: true,
                        selected: isCurrent,
                        leading: SizedBox(
                          width: 52,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isCurrent)
                                const Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: Icon(Icons.graphic_eq_rounded, size: 16, color: AppColors.primary),
                                ),
                              Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isCurrent ? AppColors.primary : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        title: Text(
                          track.title.isEmpty ? '未知曲目' : track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
                            color: isCurrent ? AppColors.primary : AppColors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          track.displayArtist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                        trailing: IconButton(
                          tooltip: '移出队列',
                          icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textSecondary),
                          onPressed: () => coordinator.removeFromQueue(i),
                        ),
                        onTap: () => coordinator.playFromQueue(i),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
