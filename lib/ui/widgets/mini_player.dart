import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/play_queue_notifier.dart';
import '../../state/playback_state_notifier.dart';
import '../pages/player_page.dart';
import 'cover_art.dart';

typedef _MiniPlayerData = ({Track? track, PlaybackStatus status});

/// 迷你播放条：仅订阅「当前曲目 + 播放状态」，进度条独立订阅进度比例。
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector2<PlaybackStateNotifier, PlayQueueNotifier, _MiniPlayerData>(
      selector: (_, p, q) => (track: p.currentTrack ?? q.currentTrack, status: p.status),
      shouldRebuild: (a, b) => a.track != b.track || a.status != b.status,
      builder: (context, data, _) {
        final track = data.track;
        if (track == null) return const SizedBox.shrink();
        final status = data.status;
        final isPlaying = status == PlaybackStatus.playing;
        final isLoading = status == PlaybackStatus.loading || status == PlaybackStatus.buffering;
        final coordinator = context.read<PlaybackCoordinator>();
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
          child: Material(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PlayerPage()),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Selector<PlaybackStateNotifier, double>(
                    selector: (_, s) {
                      if (s.duration <= Duration.zero) return 0;
                      return (s.position.inMilliseconds / s.duration.inMilliseconds).clamp(0.0, 1.0).toDouble();
                    },
                    builder: (_, progress, _) => LinearProgressIndicator(
                      value: progress,
                      minHeight: 2,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      color: AppColors.primary,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        CoverArt(imageUrl: track.coverUrl, size: 42, radius: 10, seedText: track.id),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title.isEmpty ? '未知曲目' : track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                track.displayArtist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: isPlaying ? '暂停' : '播放',
                          onPressed: isLoading ? null : coordinator.togglePlayPause,
                          icon: isLoading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(
                                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  size: 30,
                                  color: AppColors.textPrimary,
                                ),
                        ),
                        IconButton(
                          tooltip: '下一曲',
                          onPressed: () => coordinator.next(),
                          icon: const Icon(Icons.skip_next_rounded, size: 26, color: AppColors.textPrimary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
