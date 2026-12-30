import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models/playlist.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/cover_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/feedback.dart';
import 'playlist_edit_page.dart';

/// 我的歌单列表（FR-14）：新建自建歌单，点击进入歌单编辑页。
class MyPlaylistsPage extends StatelessWidget {
  const MyPlaylistsPage({super.key});

  Future<void> _create(BuildContext context) async {
    final name = await showNameInputDialog(context, title: '新建歌单', hintText: '歌单名称');
    if (name == null || !context.mounted) return;
    final playlist = await context.read<UserPlaylistNotifier>().createPlaylist(name);
    if (!context.mounted) return;
    if (playlist == null) {
      showAppSnack(context, '创建失败，请检查歌单名称');
      return;
    }
    showAppSnack(context, '已创建歌单「${playlist.name}」');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的歌单'),
        actions: [
          IconButton(
            tooltip: '新建歌单',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _create(context),
          ),
        ],
      ),
      body: Selector<UserPlaylistNotifier, List<Playlist>>(
        selector: (_, u) => u.playlists,
        builder: (context, playlists, _) {
          if (playlists.isEmpty) {
            return EmptyState(
              icon: Icons.queue_music_outlined,
              title: '还没有自建歌单',
              message: '创建歌单，把喜欢的曲目整理到一起',
              actionLabel: '新建歌单',
              onAction: () => _create(context),
            );
          }
          return ListView.builder(
            itemExtent: 72,
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: playlists.length,
            itemBuilder: (context, index) {
              final playlist = playlists[index];
              return ListTile(
                leading: CoverArt(seedText: playlist.id, size: 48, radius: 12),
                title: Text(
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                ),
                subtitle: Text(
                  '${playlist.trackCount} 首 · 更新于 ${formatDateTime(playlist.updatedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PlaylistEditPage(playlistId: playlist.id, initial: playlist),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
