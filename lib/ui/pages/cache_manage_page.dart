import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models/cache_entry.dart';
import '../../data/remote/error_mapper.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/feedback.dart';
import '../widgets/loading_placeholder.dart';

class _CacheRow {
  const _CacheRow(this.entry, this.title);

  final CacheEntry entry;
  final String title;
}

/// 缓存管理页（FR-19）：展示 sqflite 中的缓存元数据（曲目、大小、时间、是否过期），可单删或清空。
class CacheManagePage extends StatefulWidget {
  const CacheManagePage({super.key});

  @override
  State<CacheManagePage> createState() => _CacheManagePageState();
}

class _CacheManagePageState extends State<CacheManagePage> {
  List<_CacheRow>? _rows;
  int _totalBytes = 0;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final deps = context.read<AppDependencies>();
    try {
      final entries = await deps.cacheRepository.allEntries();
      var total = 0;
      final rows = <_CacheRow>[];
      for (final entry in entries) {
        total += entry.sizeBytes;
        final track = await deps.trackDao.getTrack(entry.trackId);
        final title = track == null || track.title.trim().isEmpty ? entry.trackId : track.title;
        rows.add(_CacheRow(entry, title));
      }
      rows.sort((a, b) => b.entry.updatedAt.compareTo(a.entry.updatedAt));
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _totalBytes = total;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _rows = const [];
        _error = ErrorMapper.messageOf(error);
      });
    }
  }

  Future<void> _clearAll() async {
    if (_busy) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '清空全部缓存',
      content: '将删除所有已下载的音频缓存文件，在线歌曲需要重新联网播放。',
      confirmText: '清空',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AppDependencies>().cacheRepository.clearAll();
      if (!mounted) return;
      showAppSnack(context, '缓存已清空');
      await _load();
    } catch (error) {
      if (mounted) showAppSnack(context, ErrorMapper.messageOf(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteOne(_CacheRow row) async {
    if (_busy) return;
    try {
      await context.read<AppDependencies>().cacheRepository.deleteEntry(row.entry);
      if (!mounted) return;
      showAppSnack(context, '已删除「${row.title}」的缓存');
      await _load();
    } catch (error) {
      if (mounted) showAppSnack(context, ErrorMapper.messageOf(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('缓存管理')),
      body: rows == null
          ? const LoadingView(label: '正在统计缓存…')
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.sd_storage_rounded, color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '已缓存 ${rows.length} 首',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '占用空间 ${formatBytes(_totalBytes)}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        onPressed: rows.isEmpty || _busy ? null : _clearAll,
                        child: const Text('清空全部'),
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: ErrorRetryView(
                      compact: true,
                      message: _error!,
                      onRetry: () => unawaited(_load()),
                    ),
                  ),
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: EmptyState(
                      icon: Icons.folder_off_outlined,
                      title: '暂无缓存',
                      message: '播放在线歌曲后会自动缓存到本地，离线也能继续听',
                    ),
                  )
                else ...[
                  const SizedBox(height: 12),
                  for (final row in rows)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ListTile(
                        title: Text(
                          row.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          '${formatBytes(row.entry.sizeBytes)} · 缓存于 ${formatDateTime(row.entry.updatedAt)}${row.entry.isExpired(DateTime.now().millisecondsSinceEpoch) ? ' · 已过期' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                        trailing: IconButton(
                          tooltip: '删除缓存',
                          icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.textSecondary),
                          onPressed: () => _deleteOne(row),
                        ),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}
