# MusePlay 音乐播放器

基于 Flutter 的 Android 音乐播放器：本地曲库管理 + 在线歌单/搜索/歌词 + 后台播放与通知栏/锁屏控制。实现依据《MusePlay 音乐播放器软件需求规格说明书》（FR-01 ~ FR-23、IF-01 ~ IF-08、NFR、表 6-1 / 6-3）。

## 技术栈

- Flutter 3.47 / Dart 3.13，目标平台 Android（`minSdk`/`targetSdk` 沿用 Flutter 默认值）
- 状态管理：Provider（3 个 `ChangeNotifier` + `Selector` 精准订阅）
- 网络：Dio 5（统一鉴权拦截器、缓存拦截器、错误映射拦截器）
- 音频：just_audio + audio_service + audio_session
- 本地存储：sqflite（曲库/歌单/行为/缓存元数据）+ key-value 表
- 本地媒体扫描与权限：自写 Kotlin MethodChannel（`com.museplay/media`）

## 目录结构（五层）

```
lib/
  core/        常量、错误类型、防抖器、格式化、主题
  data/
    models/    数据模型（Track、Playlist、Lyrics、Settings 等）
    local/     SQLite 数据库、各 DAO、KV 存储
    remote/    MuseApi、MockAdapter/MockData、拦截器、错误映射、缓存策略
    repositories/  曲库、用户歌单、缓存、设置仓库
  services/
    audio/     AudioEngine（just_audio/audio_service 封装）、PlaybackCoordinator、
               SourceResolver、AudioFocusManager、CacheDownloader
    library/   本地曲库同步服务
    media/     MethodChannel 网关（权限、MediaStore 查询）
  state/      PlayQueueNotifier、PlaybackStateNotifier、UserPlaylistNotifier
  ui/
    pages/     启动页、主框架、曲库、歌单广场/详情/编辑、搜索、播放器、歌词、
               收藏、最近播放、缓存管理、设置、关于等
    widgets/   迷你播放器、播放控制、进度条、歌词视图、曲目行、封面等
```

## 运行、测试与构建

```bash
flutter pub get
flutter run                 # 调试运行（默认 Mock 模式，可直接使用内置示例数据）
flutter test                # 84 个单元/组件测试
flutter analyze
flutter build apk --debug   # 产物：build/app/outputs/flutter-apk/app-debug.apk
```

Windows 下若未配置全局 `flutter` 命令，可用 `D:\flutter\bin\flutter.bat` 等价替换。

本机构建适配（仅针对当前 Windows 环境，不影响业务代码）：

- `android/gradle/wrapper/gradle-wrapper.properties` 指向腾讯镜像的 Gradle 9.5.0：模板默认的 9.3.1 在本机编译 Kotlin DSL 脚本报 Unresolved reference（官方源下载也极慢）。
- `android/app/build.gradle.kts` 的 `ndkVersion` 改为本机已安装的 `30.0.16248370`（模板默认 28.2.13676358 本机未安装）。
- `android/gradle.properties` 增加 `kotlin.incremental=false`：pub 缓存（C:）与工程（D:）跨盘符时 Kotlin 增量编译报 `different roots`。
- 若构建时出现 `'PowerShell.exe' 不是内部或外部命令`，是本机 PATH 中存在损坏引号条目导致 cmd 无法搜索其后目录，构建前把 `C:\Windows\System32\WindowsPowerShell\v1.0` 加到 PATH 最前即可（未改动系统环境变量）。
- 首次构建时 Gradle 自动向 Android SDK 安装了 Platform 36 与 CMake 3.22.1。
- 当前工作目录不是 git 仓库，未执行 git init / commit。

## 接口契约（需求 Q-01 未提供，以下为假设契约）

统一响应包裹：`{ "code": 0, "message": "ok", "data": ... }`，`code != 0` 为业务错误。所有请求先经 `POST /auth/token` 获取匿名设备令牌并注入 `Authorization: Bearer <token>`。

| 编号 | 方法与路径 | 说明 |
| --- | --- | --- |
| IF-01 | `POST /auth/token` | 请求 `{deviceId, refreshToken?}`，返回 `{access_token, refresh_token, expires_in}` |
| IF-02 | `GET /playlists/recommend` | 推荐歌单，返回 `{items: PlaylistBrief[], total}` |
| IF-03 | `GET /playlists/{id}` | 歌单详情（含 `tracks[]`） |
| IF-04 | `GET /tracks/{id}/source` | 播放地址，返回 `{url, expireAt, cacheTtlMs, bitrate, sizeBytes}` |
| IF-05 | `GET /tracks/{id}/lyric` | 歌词，返回 `{trackId, lyric}`（LRC 文本） |
| IF-06 | `GET /search?q=` | 在线搜索，返回 `{tracks: TrackDto[], playlists: PlaylistBrief[]}` |
| IF-07 | `POST/PUT/DELETE /playlists...` | 用户歌单增删改与歌曲增删 |
| IF-08 | `POST/DELETE /favorites/{trackId}` | 收藏 / 取消收藏 |

- 默认 `ApiMode.mock`：请求仍走完整 Dio 拦截器链（鉴权、缓存、错误映射），由 `MockAdapter` 返回内置示例数据，音频地址为公开示例音频。
- 设置页可切换为 `ApiMode.server` 并配置 `baseUrl`。对接真实后端时，需按实际契约调整 `lib/data/remote/muse_api.dart`、`error_mapper.dart`、`cache_policy.dart` 及 `mock_adapter.dart`。
- 缓存策略（`lib/data/remote/cache_policy.dart`）：推荐列表 5 分钟、歌单详情 24 小时、歌词 7 天、搜索 60 秒、播放地址 5 分钟；写操作与 `/auth/token` 不缓存。推荐/歌单详情/歌词允许在网络异常或服务端可重试错误（503、50000、42901）时降级返回过期缓存；搜索与播放地址不允许降级。
- 业务错误码（未提供错误码表，按默认假设）：`40000` 通用业务错误、`40001` 参数错误、`40100` 令牌失效（触发刷新并重放一次）、`40300` 无权限、`40401` 资源不存在、`42901` 请求过频、`50000` 服务内部错误；未知码值统一映射为“服务开小差了，请稍后重试”，不向 UI 暴露原始 code。

## 本地存储（SQLite + KV）

- `tracks`：本地与在线曲目元数据（含 `source`、`file_path`、`date_modified`、`size_bytes` 等），索引支持按标题/歌手/专辑排序与 LIKE 转义搜索。
- `playlists` / `playlist_tracks`：在线歌单缓存与自建歌单（自建歌单为本地事实源，云端同步为 best-effort）。
- `favorites` / `recent_plays` / `search_history`：收藏、最近播放（重复播放置顶）、搜索历史（上限 12 条）。
- `response_cache`：接口响应缓存元数据（可查、可清）。
- `kv_store`：设置、设备 ID、令牌、播放队列快照等。

## 核心实现要点

- **播放协调**：`PlaybackCoordinator` 串行管理装载/切歌/模式/队列操作；每次装载递增请求序号，过期解析或引擎装载结果直接丢弃（FR-07）；切歌时旧歌词请求不覆盖新曲目（FR-09）；自然播完按顺序/随机/单曲循环处理，队尾停在终态。
- **音频焦点与中断**：`AudioFocusManager` 结合 audio_session 处理 duck（降低音量）、焦点抢占暂停与恢复续播、用户主动暂停后不被焦点恢复打断（FR-13）、耳机拔出暂停。
- **后台与系统入口**：`MuseAudioHandler` 通过 audio_service 提供通知栏/锁屏控制与耳机按键回调。
- **歌词**：LRC 解析支持一行多时间标签、`[offset]` 偏移、`.` 与 `:` 毫秒分隔符；本地曲目读取同目录同名 `.lrc` 文件（不支持内嵌歌词）。
- **搜索防抖**：本地搜索 300ms 防抖（`Debouncer`），并丢弃过期结果。
- **曲库扫描**：Android 通过 MediaStore 查询音频，按 `date_modified`/`size` 指纹增量更新；无系统级媒体库变更广播，增量时机为进入页面、手动刷新或授权后扫描。

## 测试

`test/` 下共 84 个用例（`flutter test` 全绿）：

- `unit/lyrics_test.dart`：LRC 解析与行定位
- `unit/error_mapper_test.dart`：Dio 异常与业务码集中映射
- `unit/debouncer_test.dart`：防抖
- `unit/play_queue_notifier_test.dart`：队列操作、模式切歌下标、持久化恢复
- `unit/playback_coordinator_test.dart`：装载播放、切歌/歌词竞态、播完切歌、音频焦点、队列操作
- `unit/api_client_test.dart`：鉴权刷新/并发共享/死锁防护、缓存命中与 stale 降级、错误映射、Mock 模式 8 接口全流程
- `unit/database_test.dart`：SQLite DAO（sqflite_common_ffi）
- `widget/splash_page_test.dart`：启动页加载与错误重试

## 已知限制与需求偏差

主要几点：

1. 需求未给出 8 个接口契约（Q-01）与错误码表（Q-05），本实现使用假设契约与默认码值，并提供 Mock 模式。
2. 需求含令牌鉴权但页面清单无登录/账号 UI，采用匿名设备令牌方案。
3. 量化指标（首屏 0.6s、9ms 帧耗时、崩溃率、万级曲库等）缺少测试机型与统计口径，未做真机基准验证；列表与数据库按支持大批量数据设计（批量事务、索引、固定高度 sliver 列表）。
4. Windows 环境仅构建 Android；iOS 侧未构建验证，本地媒体扫描仅实现 Android。
5. 已在 Android 17（API 37）x86_64 模拟器（Pixel 10 Pro AVD，无窗口 + 软件渲染）上验证：曲库空态、发现页 6 个推荐歌单、歌单详情与「播放全部」、在线播放与进度、迷你播放器、播放页、播放队列弹层、LRC 歌词随进度高亮、后台播放（`dumpsys media_session` 为 `PLAYING`）、前景服务通知（上一曲/暂停/下一曲）、媒体按键暂停与续播、自建歌单新建/重命名/添加曲目/删除、收藏与最近播放跨页面一致、缓存管理统计与清空、设置页。
6. 未验证项：真机锁屏界面；本地真实音频扫描与权限授权流程（模拟器无本地音频文件，逻辑由单元测试覆盖）；同目录 `.lrc` 文件播放（单元测试覆盖）；音频焦点抢占、耳机拔出等真实中断场景（单元测试覆盖协调器逻辑）；弱网降级与真实后端联调（无服务端契约）；iOS 平台。
