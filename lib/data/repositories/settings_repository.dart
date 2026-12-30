import '../local/kv_store.dart';
import '../models/app_settings.dart';

/// 应用设置仓库：持久化在 kv_store，内存中缓存当前值。
class SettingsRepository {
  SettingsRepository(this._storage);

  static const String _key = 'app_settings';

  final KeyValueStorage _storage;
  AppSettings _current = const AppSettings();

  AppSettings get current => _current;

  Future<AppSettings> load() async {
    final json = await _storage.getJson(_key);
    if (json != null) {
      _current = AppSettings.fromJson(json);
    }
    return _current;
  }

  Future<void> save(AppSettings settings) async {
    _current = settings;
    await _storage.setJson(_key, settings.toJson());
  }
}
