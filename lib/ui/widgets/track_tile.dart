import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../state/playback_state_notifier.dart';
import '../../state/user_playlist_notifier.dart';
import 'cover_art.dart';
import 'track_menu_sheet.dart';

/// 曲目列表项：封面 + 标题（播放中显示均衡器图标）+ 歌手/专辑 + 收藏 + 更多菜单。
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    this.onTap,
    this.trailing,
    this.showFavorite = true,
    this.showMore = true,
    this.leading,
  });

  static const double height = 64;

  final Track track;
  final VoidCallback? onTap;

  /// 追加在收藏 / 更多按钮之后的额外操作（如「移出歌单」）。
  final Widget? trailing;
  final bool showFavorite;
  final bool showMore;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              leading ?? CoverArt(imageUrl: track.coverUrl, size: 44, radius: 10, seedText: track.id),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            track.title.isEmpty ? '未知曲目' : track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Selector<PlaybackStateNotifier, bool>(
                          selector: (_, s) => s.isPlaying && s.currentTrack?.id == track.id,
                          builder: (_, playing, _) => playing
                              ? const Icon(Icons.graphic_eq_rounded, size: 16, color: AppColors.primary)
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${track.displayArtist} · ${track.displayAlbum}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (showFavorite)
                Selector<UserPlaylistNotifier, bool>(
                  selector: (_, u) => u.isFavorite(track.id),
                  builder: (context, fav, _) => IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: fav ? '取消收藏' : '收藏',
                    icon: Icon(
                      fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      size: 20,
                      color: fav ? AppColors.secondary : AppColors.textSecondary,
                    ),
                    onPressed: () => context.read<UserPlaylistNotifier>().toggleFavorite(track),
                  ),
                ),
              if (showMore)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '更多操作',
                  icon: const Icon(Icons.more_horiz_rounded, size: 22, color: AppColors.textSecondary),
                  onPressed: () => showTrackMenuSheet(context, track),
                ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
