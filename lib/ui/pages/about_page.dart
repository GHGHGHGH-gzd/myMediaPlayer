import 'package:flutter/material.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';

/// 关于页：应用信息、技术栈与隐私说明。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const List<String> _stack = [
    'Flutter',
    'Provider',
    'Dio',
    'just_audio',
    'audio_service',
    'sqflite',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Center(
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(Icons.graphic_eq_rounded, size: 46, color: Color(0xFF1D0B33)),
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              AppConstants.appName,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 0.6),
            ),
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              '${AppConstants.appSlogan} · 版本 ${AppConstants.appVersion}',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 24),
          const _AboutCard(
            title: '产品简介',
            child: Text(
              'MusePlay 是一款本地优先的音乐播放器：管理设备本地曲库、浏览在线推荐歌单、自建歌单与收藏，支持后台播放、锁屏 / 通知栏控制、逐行歌词与离线缓存。',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.6),
            ),
          ),
          const SizedBox(height: 12),
          _AboutCard(
            title: '技术栈',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in _stack)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      item,
                      style: const TextStyle(fontSize: 12, color: AppColors.primary),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const _AboutCard(
            title: '隐私说明',
            child: Text(
              '本地曲库索引仅保存在应用私有数据库；读取本地音频用于建立曲库索引，不会上传本地文件列表。搜索关键词、自建歌单与播放记录保存在本机，用于展示历史与冷启动恢复。',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.6),
            ),
          ),
          const SizedBox(height: 12),
          const _AboutCard(
            title: '反馈与建议',
            child: Text(
              '如在使用中遇到问题或有改进建议，请联系应用维护者反馈，并尽量附上机型、系统版本与复现步骤，便于快速定位问题。',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
