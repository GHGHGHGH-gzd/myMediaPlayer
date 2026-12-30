import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/playlist.dart';
import '../../data/models/track.dart';
import '../../state/user_playlist_notifier.dart';
import 'confirm_dialog.dart';
import 'cover_art.dart';
import 'feedback.dart';

/// 添加到歌单面板：选择已有自建歌单或新建歌单并加入。
Future<void> showAddToPlaylistSheet(BuildContext context, {required List<Track> tracks}) async {
  if (tracks.isEmpty) return;
  final addedTo = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddToPlaylistSheet(tracks: tracks),
  );
  if (addedTo == null || !context.mounted) return;
  showAppSnack(context, '已添加到「$addedTo」');
}

class _AddToPlaylistSheet extends StatelessWidget {
  const _AddToPlaylistSheet({required this.tracks});

  final List<Track> tracks;

  Future<void> _createAndAdd(BuildContext context) async {
    final name = await showNameInputDialog(context, title: '新建歌单', hintText: '歌单名称');
    if (name == null || !context.mounted) return;
    final notifier = context.read<UserPlaylistNotifier>();
    final playlist = await notifier.createPlaylist(name);
    if (playlist == null) return;
    await notifier.addTracksToPlaylist(playlist.id, tracks);
    if (!context.mounted) return;
    Navigator.of(context).pop(playlist.name);
  }

  Future<void> _addTo(BuildContext context, Playlist playlist) async {
    final notifier = context.read<UserPlaylistNotifier>();
    await notifier.addTracksToPlaylist(playlist.id, tracks);
    if (!context.mounted) return;
    Navigator.of(context).pop(playlist.name);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.62;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  const Text('添加到歌单', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text(
                    '已选 ${tracks.length} 首',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.add_rounded, color: AppColors.primary),
              ),
              title: const Text('新建歌单并添加'),
              onTap: () => _createAndAdd(context),
            ),
            const Divider(height: 1),
            Flexible(
              child: Selector<UserPlaylistNotifier, List<Playlist>>(
                selector: (_, u) => u.playlists,
                builder: (context, playlists, _) {
                  if (playlists.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28, horizontal: 24),
                      child: Text(
                        '还没有自建歌单，点击上方「新建歌单并添加」创建',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlists.length,
                    itemBuilder: (context, index) {
                      final playlist = playlists[index];
                      return ListTile(
                        leading: CoverArt(seedText: playlist.id, size: 40, radius: 10),
                        title: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${playlist.trackCount} 首',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                        onTap: () => _addTo(context, playlist),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
