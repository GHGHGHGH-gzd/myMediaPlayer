import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/add_to_playlist_sheet.dart';
import '../widgets/cover_art.dart';
import '../widgets/feedback.dart';

/// 曲目详情：封面、基础信息与播放 / 收藏 / 加歌单 / 入队操作。
class TrackDetailPage extends StatelessWidget {
  const TrackDetailPage({super.key, required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final coordinator = context.read<PlaybackCoordinator>();
    final buttonStyle = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 44),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('曲目详情')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          children: [
            Center(
              child: SizedBox(
                width: 216,
                height: 216,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 36,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: CoverArt(
                    imageUrl: track.coverUrl,
                    expand: true,
                    radius: 24,
                    seedText: track.id,
                    iconSize: 72,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              track.title.isEmpty ? '未知曲目' : track.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              track.displayArtist,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => coordinator.playTracks([track]),
                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                    label: const Text('播放'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Selector<UserPlaylistNotifier, bool>(
                    selector: (_, u) => u.isFavorite(track.id),
                    builder: (context, fav, _) => OutlinedButton.icon(
                      style: buttonStyle,
                      onPressed: () => context.read<UserPlaylistNotifier>().toggleFavorite(track),
                      icon: Icon(
                        fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 18,
                        color: fav ? AppColors.secondary : null,
                      ),
                      label: Text(fav ? '已收藏' : '收藏'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: buttonStyle,
                    onPressed: () => showAddToPlaylistSheet(context, tracks: [track]),
                    icon: const Icon(Icons.playlist_add_rounded, size: 18),
                    label: const Text('歌单'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () async {
                  await coordinator.appendToQueue([track]);
                  if (context.mounted) showAppSnack(context, '已加入播放队列');
                },
                icon: const Icon(Icons.queue_music_rounded, size: 18),
                label: const Text('加入播放队列'),
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  _InfoRow(label: '来源', value: track.isLocal ? '本地曲库' : '在线曲库'),
                  _InfoRow(label: '歌手', value: track.displayArtist),
                  _InfoRow(label: '专辑', value: track.displayAlbum),
                  _InfoRow(label: '时长', value: formatDurationMs(track.durationMs)),
                  if (track.sizeBytes != null && track.sizeBytes! > 0)
                    _InfoRow(label: '文件大小', value: formatBytes(track.sizeBytes!)),
                  if (track.isLocal && (track.filePath ?? '').isNotEmpty)
                    _InfoRow(label: '文件路径', value: track.filePath!, multiline: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.multiline = false});

  final String label;
  final String value;
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: multiline ? 4 : 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
