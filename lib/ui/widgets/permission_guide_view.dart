import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 本地音频访问授权引导（NFR-09）：说明用途并提供授权 / 前往系统设置入口。
class PermissionGuideView extends StatelessWidget {
  const PermissionGuideView({
    super.key,
    required this.onRequestPermission,
    required this.onOpenSettings,
  });

  final VoidCallback onRequestPermission;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: AppColors.surfaceHigh,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.perm_media_outlined, size: 34, color: AppColors.primary),
            ),
            const SizedBox(height: 18),
            const Text(
              '允许访问设备音频',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'MusePlay 需要读取本地音乐文件来建立曲库索引。音频文件仅在本机处理，不会上传。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onRequestPermission,
              icon: const Icon(Icons.music_note_rounded, size: 18),
              label: const Text('授权并扫描'),
            ),
            const SizedBox(height: 6),
            TextButton(onPressed: onOpenSettings, child: const Text('前往系统设置')),
          ],
        ),
      ),
    );
  }
}
