import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/play_queue_notifier.dart';
import '../../state/playback_state_notifier.dart';
import '../../state/user_playlist_notifier.dart';

/// 播放控制按钮组：播放模式、上一曲、播放/暂停、下一曲、收藏。
class PlayerControls extends StatelessWidget {
  const PlayerControls({super.key});

  static IconData modeIcon(PlayMode mode) {
    switch (mode) {
      case PlayMode.order:
        return Icons.repeat_rounded;
      case PlayMode.shuffle:
        return Icons.shuffle_rounded;
      case PlayMode.repeatOne:
        return Icons.repeat_one_rounded;
    }
  }

  static PlayMode nextMode(PlayMode mode) {
    switch (mode) {
      case PlayMode.order:
        return PlayMode.shuffle;
      case PlayMode.shuffle:
        return PlayMode.repeatOne;
      case PlayMode.repeatOne:
        return PlayMode.order;
    }
  }

  @override
  Widget build(BuildContext context) {
    final coordinator = context.read<PlaybackCoordinator>();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Selector<PlayQueueNotifier, PlayMode>(
          selector: (_, q) => q.mode,
          builder: (context, mode, _) => IconButton(
            tooltip: '播放模式：${mode.label}',
            icon: Icon(modeIcon(mode), size: 22, color: AppColors.textSecondary),
            onPressed: () => coordinator.setMode(nextMode(mode)),
          ),
        ),
        IconButton(
          tooltip: '上一曲',
          icon: const Icon(Icons.skip_previous_rounded, size: 36, color: AppColors.textPrimary),
          onPressed: () => coordinator.previous(),
        ),
        Selector<PlaybackStateNotifier, PlaybackStatus>(
          selector: (_, s) => s.status,
          builder: (context, status, _) {
            final loading = status == PlaybackStatus.loading || status == PlaybackStatus.buffering;
            final playing = status == PlaybackStatus.playing;
            return GestureDetector(
              onTap: loading ? null : coordinator.togglePlayPause,
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Center(
                  child: loading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Color(0xFF1D0B33),
                          ),
                        )
                      : Icon(
                          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 38,
                          color: const Color(0xFF1D0B33),
                        ),
                ),
              ),
            );
          },
        ),
        IconButton(
          tooltip: '下一曲',
          icon: const Icon(Icons.skip_next_rounded, size: 36, color: AppColors.textPrimary),
          onPressed: () => coordinator.next(),
        ),
        Selector<PlaybackStateNotifier, String?>(
          selector: (_, s) => s.currentTrack?.id,
          builder: (context, trackId, _) {
            if (trackId == null) return const SizedBox(width: 40);
            return Selector<UserPlaylistNotifier, bool>(
              selector: (_, u) => u.isFavorite(trackId),
              builder: (context, fav, _) => IconButton(
                tooltip: fav ? '取消收藏' : '收藏',
                icon: Icon(
                  fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  size: 24,
                  color: fav ? AppColors.secondary : AppColors.textSecondary,
                ),
                onPressed: () {
                  final track = context.read<PlaybackStateNotifier>().currentTrack;
                  if (track != null) context.read<UserPlaylistNotifier>().toggleFavorite(track);
                },
              ),
            );
          },
        ),
      ],
    );
  }
}
