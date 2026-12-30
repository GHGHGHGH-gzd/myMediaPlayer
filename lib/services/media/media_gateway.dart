import 'package:flutter/services.dart';

import '../../data/models/device_audio.dart';

/// 设备本地音频网关：通过 MethodChannel 调用 Android MediaStore 查询音乐文件与权限。
/// 非 Android 平台 / 插件缺失时安全兜底为空结果。
class MediaGateway {
  MediaGateway({MethodChannel? channel}) : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.museplay/media';

  final MethodChannel _channel;

  Future<bool> checkAudioPermission() => _invokeBool('checkAudioPermission');

  Future<bool> requestAudioPermission() => _invokeBool('requestAudioPermission');

  Future<bool> checkNotificationPermission() => _invokeBool('checkNotificationPermission');

  Future<bool> requestNotificationPermission() => _invokeBool('requestNotificationPermission');

  Future<void> openAppSettings() async {
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } catch (_) {
      // 无法打开系统设置页时忽略。
    }
  }

  Future<List<DeviceAudio>> queryDeviceAudio() async {
    try {
      final result = await _channel.invokeMethod<List<dynamic>>('queryAudio');
      if (result == null) return const [];
      return [
        for (final item in result)
          if (item is Map) DeviceAudio.fromMap(item.cast<Object?, Object?>()),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<bool> _invokeBool(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
