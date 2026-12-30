import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/user_playlist_notifier.dart';
import '../pages/track_detail_page.dart';
import 'add_to_playlist_sheet.dart';
import 'cover_art.dart';
import 'feedback.dart';

enum _TrackAction { toggleFavorite, addToPlaylist, enqueue, details }

/// 曲目更多操作面板：收藏、添加到歌单、加入播放队列、查看详情。
Future<void> showTrackMenuSheet(BuildContext context, Track track) async {
  final action = await showModalBottomSheet<_TrackAction>(
    context: context,
    builder: (_) => _TrackMenuSheet(track: track),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _TrackAction.toggleFavorite:
      await context.read<UserPlaylistNotifier>().toggleFavorite(track);
    case _TrackAction.addToPlaylist:
      await showAddToPlaylistSheet(context, tracks: [track]);
    case _TrackAction.enqueue:
      await context.read<PlaybackCoordinator>().appendToQueue([track]);
      if (!context.mounted) return;
      showAppSnack(context, '已加入播放队列');
    case _TrackAction.details:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => TrackDetailPage(track: track)),
      );
  }
}

class _TrackMenuSheet extends StatelessWidget {
  const _TrackMenuSheet({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Row(
              children: [
                CoverArt(imageUrl: track.coverUrl, size: 46, seedText: track.id),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title.isEmpty ? '未知曲目' : track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${track.displayArtist} · ${track.displayAlbum}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Selector<UserPlaylistNotifier, bool>(
            selector: (_, u) => u.isFavorite(track.id),
            builder: (context, fav, _) => ListTile(
              leading: Icon(
                fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: 22,
                color: fav ? AppColors.secondary : null,
              ),
              title: Text(fav ? '取消收藏' : '收藏到我喜欢'),
              onTap: () => Navigator.of(context).pop(_TrackAction.toggleFavorite),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded, size: 22),
            title: const Text('添加到歌单'),
            onTap: () => Navigator.of(context).pop(_TrackAction.addToPlaylist),
          ),
          ListTile(
            leading: const Icon(Icons.queue_music_rounded, size: 22),
            title: const Text('加入播放队列'),
            onTap: () => Navigator.of(context).pop(_TrackAction.enqueue),
          ),
          ListTile(
            leading: const Icon(Icons.article_outlined, size: 22),
            title: const Text('查看曲目详情'),
            onTap: () => Navigator.of(context).pop(_TrackAction.details),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}
