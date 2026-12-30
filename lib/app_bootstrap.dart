import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'data/local/app_database.dart';
import 'data/local/behavior_dao.dart';
import 'data/local/cache_dao.dart';
import 'data/local/kv_store.dart';
import 'data/local/playlist_dao.dart';
import 'data/local/response_cache_dao.dart';
import 'data/local/track_dao.dart';
import 'data/remote/api_client.dart';
import 'data/repositories/cache_repository.dart';
import 'data/repositories/music_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/user_playlist_repository.dart';
import 'services/audio/audio_focus_manager.dart';
import 'services/audio/cache_downloader.dart';
import 'services/audio/muse_audio_handler.dart';
import 'services/audio/playback_coordinator.dart';
import 'services/audio/source_resolver.dart';
import 'services/library/library_sync_service.dart';
import 'services/media/media_gateway.dart';
import 'state/play_queue_notifier.dart';
import 'state/playback_state_notifier.dart';
import 'state/user_playlist_notifier.dart';

/// 应用级依赖容器：在 main 阶段装配一次，经 Provider 注入到 UI。
class AppDependencies {
  AppDependencies({
    required this.database,
    required this.storage,
    required this.trackDao,
    required this.playlistDao,
    required this.behaviorDao,
    required this.cacheDao,
    required this.responseCacheDao,
    required this.settingsRepository,
    required this.apiClient,
    required this.musicRepository,
    required this.cacheRepository,
    required this.cacheDownloader,
    required this.sourceResolver,
    required this.userPlaylistRepository,
    required this.mediaGateway,
    required this.librarySyncService,
    required this.playQueue,
    required this.playbackState,
    required this.userPlaylist,
    required this.audioHandler,
    required this.audioFocusManager,
    required this.coordinator,
    required this.bootstrapDuration,
  });

  final AppDatabase database;
  final KeyValueStore storage;
  final TrackDao trackDao;
  final PlaylistDao playlistDao;
  final BehaviorDao behaviorDao;
  final CacheDao cacheDao;
  final ResponseCacheDao responseCacheDao;
  final SettingsRepository settingsRepository;
  final ApiClient apiClient;
  final MusicRepository musicRepository;
  final CacheRepository cacheRepository;
  final CacheDownloader cacheDownloader;
  final SourceResolver sourceResolver;
  final UserPlaylistRepository userPlaylistRepository;
  final MediaGateway mediaGateway;
  final LibrarySyncService librarySyncService;
  final PlayQueueNotifier playQueue;
  final PlaybackStateNotifier playbackState;
  final UserPlaylistNotifier userPlaylist;
  final MuseAudioHandler audioHandler;
  final AudioFocusManager audioFocusManager;
  final PlaybackCoordinator coordinator;
  final Duration bootstrapDuration;
}

/// 启动装配：数据库 → 设置 → 网络层 → 仓库 → 状态层（仅读本地快照，不阻塞网络）→ 播放服务。
class AppBootstrap {
  AppBootstrap._();

  static Future<AppDependencies> create() async {
    final stopwatch = Stopwatch()..start();

    // 1. 本地数据库（首屏只依赖本地索引，不做全量媒体扫描与阻塞式网络请求）。
    final database = AppDatabase();
    await database.database;
    final storage = KeyValueStore(database);
    final trackDao = TrackDao(database);
    final playlistDao = PlaylistDao(database);
    final behaviorDao = BehaviorDao(database);
    final cacheDao = CacheDao(database);
    final responseCacheDao = ResponseCacheDao(database);

    // 2. 设置与网络层（错误映射 → 缓存 → 鉴权三层拦截器）。
    final settingsRepository = SettingsRepository(storage);
    final settings = await settingsRepository.load();
    final apiClient = ApiClient(
      cacheStore: responseCacheDao,
      storage: storage,
      settings: settings,
    );
    await apiClient.init();

    // 3. 仓库层。
    final musicRepository = MusicRepository(
      api: apiClient.api,
      trackDao: trackDao,
      playlistDao: playlistDao,
    );
    final supportDir = await getApplicationSupportDirectory();
    final cacheRepository = CacheRepository(
      cacheDao: cacheDao,
      cacheDirectory: Directory(p.join(supportDir.path, 'audio_cache')),
    );
    final cacheDownloader = CacheDownloader(repository: cacheRepository);
    final sourceResolver = SourceResolver(
      api: apiClient.api,
      cacheRepository: cacheRepository,
      downloader: cacheDownloader,
      autoCacheOnline: () => settingsRepository.current.autoCacheOnline,
    );
    final userPlaylistRepository = UserPlaylistRepository(
      playlistDao: playlistDao,
      behaviorDao: behaviorDao,
      trackDao: trackDao,
      api: apiClient.api,
    );

    // 4. 状态层：固定 3 个 ChangeNotifier。
    final playQueue = PlayQueueNotifier(storage: storage);
    final playbackState = PlaybackStateNotifier();
    final userPlaylist = UserPlaylistNotifier(userPlaylistRepository);
    await Future.wait([
      playQueue.restore(),
      userPlaylist.load(),
    ]);

    // 5. 播放服务层：audio_service 前台服务 + just_audio + 音频焦点。
    final audioHandler = await AudioService.init<MuseAudioHandler>(
      builder: () => MuseAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.museplay.museplay.channel.audio',
        androidNotificationChannelName: 'MusePlay 播放状态',
        androidNotificationChannelDescription: '显示正在播放的曲目与播放控制',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        artDownscaleWidth: 400,
        artDownscaleHeight: 400,
        fastForwardInterval: Duration(seconds: 10),
        rewindInterval: Duration(seconds: 10),
      ),
    );
    final audioFocusManager = SystemAudioFocusManager();
    final coordinator = PlaybackCoordinator(
      engine: audioHandler,
      queue: playQueue,
      playback: playbackState,
      sourceResolver: sourceResolver,
      focusManager: audioFocusManager,
      onlineLyricFetcher: (trackId) async => (await apiClient.api.fetchLyric(trackId)).data,
      onTrackStarted: userPlaylist.recordRecentSilently,
    );
    audioHandler.delegate = coordinator;
    coordinator.start();

    // 6. 本地曲库同步（按需触发，不在启动路径上）。
    final mediaGateway = MediaGateway();
    final librarySyncService = LibrarySyncService(
      gateway: mediaGateway,
      trackDao: trackDao,
      storage: storage,
    );

    stopwatch.stop();
    debugPrint('[MusePlay] bootstrap finished in ${stopwatch.elapsedMilliseconds}ms');

    return AppDependencies(
      database: database,
      storage: storage,
      trackDao: trackDao,
      playlistDao: playlistDao,
      behaviorDao: behaviorDao,
      cacheDao: cacheDao,
      responseCacheDao: responseCacheDao,
      settingsRepository: settingsRepository,
      apiClient: apiClient,
      musicRepository: musicRepository,
      cacheRepository: cacheRepository,
      cacheDownloader: cacheDownloader,
      sourceResolver: sourceResolver,
      userPlaylistRepository: userPlaylistRepository,
      mediaGateway: mediaGateway,
      librarySyncService: librarySyncService,
      playQueue: playQueue,
      playbackState: playbackState,
      userPlaylist: userPlaylist,
      audioHandler: audioHandler,
      audioFocusManager: audioFocusManager,
      coordinator: coordinator,
      bootstrapDuration: stopwatch.elapsed,
    );
  }
}
