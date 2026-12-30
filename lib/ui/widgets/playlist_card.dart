import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/models/playlist.dart';
import 'cover_art.dart';

/// 歌单卡片：封面 + 名称 + 曲目数，用于歌单广场网格。
class PlaylistCard extends StatelessWidget {
  const PlaylistCard({super.key, required this.playlist, this.onTap});

  final Playlist playlist;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Hero(
              tag: 'playlist-cover-${playlist.id}',
              child: CoverArt(
                imageUrl: playlist.coverUrl,
                expand: true,
                radius: 16,
                seedText: playlist.id,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            playlist.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            '${playlist.trackCount} 首',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
