import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/app_list_tile.dart';
import 'about_page.dart';
import 'favorites_page.dart';
import 'my_playlists_page.dart';
import 'recent_page.dart';
import 'settings_page.dart';

/// 我的页面：用户歌单 / 收藏 / 最近播放 / 设置 / 关于入口。
class MyPage extends StatelessWidget {
  const MyPage({super.key});

  static void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4A2E86), Color(0xFF7A3E8E)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: AppColors.brandGradient,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(Icons.graphic_eq_rounded, size: 32, color: Color(0xFF1D0B33)),
                ),
                const SizedBox(width: 14),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppConstants.appName,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 4),
                    Text(
                      AppConstants.appSlogan,
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Selector<UserPlaylistNotifier, int>(
                  selector: (_, u) => u.playlists.length,
                  builder: (context, count, _) => AppListTile(
                    icon: Icons.queue_music_rounded,
                    title: '我的歌单',
                    subtitle: '$count 个歌单',
                    onTap: () => _push(context, const MyPlaylistsPage()),
                  ),
                ),
                const Divider(height: 1, indent: 12, endIndent: 12),
                Selector<UserPlaylistNotifier, int>(
                  selector: (_, u) => u.favoriteIds.length,
                  builder: (context, count, _) => AppListTile(
                    icon: Icons.favorite_rounded,
                    title: '我喜欢的音乐',
                    subtitle: '$count 首',
                    iconColor: AppColors.secondary,
                    onTap: () => _push(context, const FavoritesPage()),
                  ),
                ),
                const Divider(height: 1, indent: 12, endIndent: 12),
                Selector<UserPlaylistNotifier, int>(
                  selector: (_, u) => u.recent.length,
                  builder: (context, count, _) => AppListTile(
                    icon: Icons.history_rounded,
                    title: '最近播放',
                    subtitle: '$count 首',
                    onTap: () => _push(context, const RecentPage()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                AppListTile(
                  icon: Icons.settings_rounded,
                  title: '设置',
                  iconColor: AppColors.success,
                  onTap: () => _push(context, const SettingsPage()),
                ),
                const Divider(height: 1, indent: 12, endIndent: 12),
                AppListTile(
                  icon: Icons.info_rounded,
                  title: '关于 MusePlay',
                  iconColor: const Color(0xFF6DD5FA),
                  onTap: () => _push(context, const AboutPage()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
