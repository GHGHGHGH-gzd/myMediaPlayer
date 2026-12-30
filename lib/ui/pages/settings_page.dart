import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models/app_settings.dart';
import '../widgets/app_list_tile.dart';
import '../widgets/feedback.dart';
import 'about_page.dart';
import 'cache_manage_page.dart';

/// 设置页：数据源切换（示例数据 / 真实后端）、服务器地址、自动缓存、缓存管理、通知权限、关于。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  AppSettings _settings = const AppSettings();
  int _cacheBytes = 0;
  bool _notificationGranted = false;

  @override
  void initState() {
    super.initState();
    _settings = context.read<AppDependencies>().settingsRepository.current;
    unawaited(_refreshInfo());
  }

  Future<void> _refreshInfo() async {
    final deps = context.read<AppDependencies>();
    try {
      final (granted, bytes) = await (
        deps.mediaGateway.checkNotificationPermission(),
        deps.cacheRepository.totalBytes(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _notificationGranted = granted;
        _cacheBytes = bytes;
      });
    } catch (_) {
      // 统计失败不影响设置页展示。
    }
  }

  Future<void> _updateSettings(AppSettings next, {String? toast}) async {
    final deps = context.read<AppDependencies>();
    final modeChanged = next.apiMode != _settings.apiMode;
    await deps.settingsRepository.save(next);
    deps.apiClient.applySettings(next);
    if (modeChanged) {
      // 数据源切换后清空接口响应缓存，避免不同后端的缓存互相污染。
      await deps.responseCacheDao.clear();
    }
    if (!mounted) return;
    setState(() => _settings = next);
    if (toast != null) showAppSnack(context, toast);
  }

  Future<void> _editBaseUrl() async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => _BaseUrlDialog(initialValue: _settings.serverBaseUrl),
    );
    if (url == null || !mounted) return;
    if (url == _settings.serverBaseUrl) return;
    await _updateSettings(_settings.copyWith(serverBaseUrl: url), toast: '服务器地址已更新');
  }

  Future<void> _requestNotification() async {
    if (_notificationGranted) return;
    final gateway = context.read<AppDependencies>().mediaGateway;
    final granted = await gateway.requestNotificationPermission();
    if (!mounted) return;
    setState(() => _notificationGranted = granted);
    if (!granted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('未获得通知权限，锁屏与通知栏控制可能无法显示'),
            action: SnackBarAction(
              label: '去设置',
              onPressed: () => unawaited(gateway.openAppSettings()),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          const _SectionLabel('接口与缓存'),
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('数据源', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 3),
                    const Text(
                      '示例数据使用内置 Mock 接口（同样经过完整拦截器链）；对接真实后端请填写服务器地址',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ApiMode>(
                        segments: const [
                          ButtonSegment(
                            value: ApiMode.mock,
                            icon: Icon(Icons.science_outlined, size: 18),
                            label: Text('示例数据'),
                          ),
                          ButtonSegment(
                            value: ApiMode.server,
                            icon: Icon(Icons.dns_outlined, size: 18),
                            label: Text('真实后端'),
                          ),
                        ],
                        selected: {_settings.apiMode},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          final mode = selection.first;
                          if (mode == _settings.apiMode) return;
                          unawaited(
                            _updateSettings(
                              _settings.copyWith(apiMode: mode),
                              toast: mode == ApiMode.mock ? '已切换到示例数据' : '已切换到真实后端',
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              if (_settings.apiMode == ApiMode.server) ...[
                const Divider(height: 1, indent: 12, endIndent: 12),
                AppListTile(
                  icon: Icons.link_rounded,
                  title: '服务器地址',
                  subtitle: _settings.serverBaseUrl,
                  onTap: _editBaseUrl,
                ),
              ],
              const Divider(height: 1, indent: 12, endIndent: 12),
              AppSwitchTile(
                icon: Icons.download_for_offline_outlined,
                title: '自动缓存在线歌曲',
                subtitle: '播放在线曲目时自动下载到本地缓存，离线也能听',
                value: _settings.autoCacheOnline,
                onChanged: (value) => unawaited(
                  _updateSettings(
                    _settings.copyWith(autoCacheOnline: value),
                    toast: value ? '已开启自动缓存' : '已关闭自动缓存',
                  ),
                ),
              ),
              const Divider(height: 1, indent: 12, endIndent: 12),
              AppListTile(
                icon: Icons.storage_rounded,
                title: '缓存管理',
                subtitle: '已占用 ${formatBytes(_cacheBytes)}',
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CacheManagePage()),
                  );
                  if (mounted) unawaited(_refreshInfo());
                },
              ),
            ],
          ),
          const _SectionLabel('权限'),
          _Card(
            children: [
              AppListTile(
                icon: Icons.notifications_active_outlined,
                title: '通知权限',
                subtitle: '用于展示播放状态与锁屏 / 通知栏控制（Android 13 及以上需要授权）',
                trailing: Text(
                  _notificationGranted ? '已授权' : '未授权',
                  style: TextStyle(
                    fontSize: 12,
                    color: _notificationGranted ? AppColors.success : AppColors.textSecondary,
                  ),
                ),
                onTap: _requestNotification,
              ),
            ],
          ),
          const _SectionLabel('其他'),
          _Card(
            children: [
              AppListTile(
                icon: Icons.info_outline_rounded,
                title: '关于 MusePlay',
                subtitle: '版本 ${AppConstants.appVersion}',
                iconColor: const Color(0xFF6DD5FA),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AboutPage()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }
}

class _BaseUrlDialog extends StatefulWidget {
  const _BaseUrlDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_BaseUrlDialog> createState() => _BaseUrlDialogState();
}

class _BaseUrlDialogState extends State<_BaseUrlDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialValue);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    var value = _controller.text.trim();
    if (value.endsWith('/')) value = value.substring(0, value.length - 1);
    final uri = Uri.tryParse(value);
    final valid = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    if (!valid) {
      setState(() => _error = '请输入以 http:// 或 https:// 开头的有效地址');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('服务器地址'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          hintText: 'https://api.example.com/api/v1',
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消', style: TextStyle(color: AppColors.textSecondary)),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text(
            '保存',
            style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
