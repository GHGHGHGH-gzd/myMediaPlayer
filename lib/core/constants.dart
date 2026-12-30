/// 全局常量：缓存策略、防抖时长、应用信息。
class AppConstants {
  AppConstants._();

  static const String appName = 'MusePlay';
  static const String appVersion = '1.0.0';
  static const String appSlogan = '听见每一刻';

  /// 搜索输入防抖（FR-16）。
  static const Duration searchDebounce = Duration(milliseconds: 300);

  /// 本地曲库分页/批量大小。
  static const int dbBatchSize = 500;

  /// 歌词行高，用于自动滚动定位。
  static const double lyricLineHeight = 46;

  /// 播放进度上报节流间隔由 just_audio positionStream 决定（约 200ms）。
  static const String mockBaseUrl = 'https://mock.museplay.local/api/v1';
  static const String defaultServerBaseUrl = 'https://api.museplay.example.com/api/v1';
}
