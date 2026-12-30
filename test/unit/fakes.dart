import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:museplay/data/local/kv_store.dart';
import 'package:museplay/data/local/response_cache_dao.dart';
import 'package:museplay/data/models/track.dart';
import 'package:museplay/services/audio/audio_engine.dart';
import 'package:museplay/services/audio/audio_focus_manager.dart';
import 'package:museplay/services/audio/source_resolver.dart';

/// 内存 KV 存储，替代 sqflite 版本用于单元测试。
class FakeKeyValueStorage implements KeyValueStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<Map<String, dynamic>?> getJson(String key) async {
    final raw = values[key];
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  Future<void> setJson(String key, Object value) async {
    values[key] = jsonEncode(value);
  }

  @override
  Future<int?> getInt(String key) async => int.tryParse(values[key] ?? '');

  @override
  Future<void> setInt(String key, int value) async {
    values[key] = '$value';
  }

  @override
  Future<bool?> getBool(String key) async {
    final raw = values[key];
    return raw == null ? null : raw == 'true';
  }

  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = '$value';
  }
}

/// 内存接口响应缓存，替代 sqflite 版本用于单元测试。
class FakeCacheStore implements ResponseCacheStore {
  final Map<String, ResponseCacheEntry> entries = {};
  int putCount = 0;

  @override
  Future<ResponseCacheEntry?> get(String key) async => entries[key];

  @override
  Future<void> put(String key, String body, int expiresAt) async {
    putCount++;
    entries[key] = ResponseCacheEntry(body: body, expiresAt: expiresAt);
  }

  @override
  Future<void> clear() async {
    entries.clear();
  }
}

/// 可编程 HTTP 适配器：按请求顺序执行脚本化响应，并记录每个请求。
class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.handlers);

  final List<ResponseBody Function(RequestOptions options)> handlers;
  final List<RequestOptions> requests = [];

  /// 请求发出时的 Authorization 头快照（RequestOptions 对象在令牌重试时会被原地改写）。
  final List<String?> authorizations = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    authorizations.add(options.headers['Authorization'] as String?);
    if (requests.length > handlers.length) {
      throw StateError('Unexpected request #${requests.length}: ${options.method} ${options.path}');
    }
    return handlers[requests.length - 1](options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(int statusCode, Object? body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ResponseBody okBody(Object? data) => jsonBody(200, {'code': 0, 'message': 'ok', 'data': data});

ResponseBody errorBody(int statusCode, int code, [String message = 'error']) {
  return jsonBody(statusCode, {'code': code, 'message': message, 'data': null});
}

/// 假音频引擎：记录调用并通过流手动驱动状态事件。
class FakeAudioEngine implements AudioEngine {
  final StreamController<EngineState> _state = StreamController<EngineState>.broadcast();
  final StreamController<Duration> _position = StreamController<Duration>.broadcast();
  final StreamController<Duration?> _duration = StreamController<Duration?>.broadcast();
  final StreamController<Duration> _buffered = StreamController<Duration>.broadcast();
  final StreamController<String> _error = StreamController<String>.broadcast();

  final List<Uri> loadedUris = [];
  final List<Duration> seeks = [];
  final List<double> volumes = [];
  final List<bool> loopOnes = [];
  final List<NowPlayingInfo?> nowPlaying = [];
  final List<List<NowPlayingInfo>> queues = [];
  int? lastQueueIndex;
  bool? lastRepeatOne;
  bool? lastShuffle;

  Duration? loadDuration = const Duration(minutes: 3);
  final Map<String, Duration?> durationsByUri = {};
  final Map<String, Completer<Duration?>> loadHolders = {};

  int playCount = 0;
  int pauseCount = 0;
  int stopCount = 0;
  bool isDisposed = false;

  @override
  Stream<EngineState> get stateStream => _state.stream;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<Duration?> get durationStream => _duration.stream;

  @override
  Stream<Duration> get bufferedStream => _buffered.stream;

  @override
  Stream<String> get errorStream => _error.stream;

  @override
  Duration get currentPosition => Duration.zero;

  @override
  bool get isPlaying => false;

  @override
  Future<Duration?> engineLoad(Uri uri) async {
    loadedUris.add(uri);
    final holder = loadHolders[uri.toString()];
    if (holder != null) return holder.future;
    final key = uri.toString();
    return durationsByUri.containsKey(key) ? durationsByUri[key] : loadDuration;
  }

  @override
  Future<void> enginePlay() async {
    playCount++;
    _state.add(const EngineState(playing: true, phase: EnginePhase.ready));
  }

  @override
  Future<void> enginePause() async {
    pauseCount++;
    _state.add(const EngineState(playing: false, phase: EnginePhase.ready));
  }

  @override
  Future<void> engineSeek(Duration position) async {
    seeks.add(position);
  }

  @override
  Future<void> engineStop() async {
    stopCount++;
    _state.add(const EngineState(playing: false, phase: EnginePhase.idle));
  }

  @override
  Future<void> engineSetVolume(double volume) async {
    volumes.add(volume);
  }

  @override
  Future<void> engineSetLoopOne(bool enabled) async {
    loopOnes.add(enabled);
  }

  @override
  void engineUpdateNowPlaying(NowPlayingInfo? info) {
    nowPlaying.add(info);
  }

  @override
  void engineUpdateQueue(List<NowPlayingInfo> items, int currentIndex) {
    queues.add(items);
    lastQueueIndex = currentIndex;
  }

  @override
  void engineUpdateModes({required bool repeatOne, required bool shuffle}) {
    lastRepeatOne = repeatOne;
    lastShuffle = shuffle;
  }

  void emitState(EngineState state) => _state.add(state);

  void emitPosition(Duration position) => _position.add(position);

  void emitDuration(Duration? duration) => _duration.add(duration);

  void emitBuffered(Duration buffered) => _buffered.add(buffered);

  void emitError(String message) => _error.add(message);

  @override
  Future<void> dispose() async {
    isDisposed = true;
    await _state.close();
    await _position.close();
    await _duration.close();
    await _buffered.close();
    await _error.close();
  }
}

/// 假音源解析器：可按住指定曲目模拟慢请求，也可注入错误。
class FakeSourceResolver implements TrackSourceResolver {
  final Map<String, Completer<ResolvedSource>> manual = {};
  final List<String> requested = [];
  Object? nextError;
  int resolveCount = 0;

  Completer<ResolvedSource> hold(String trackId) {
    return manual[trackId] = Completer<ResolvedSource>();
  }

  @override
  Future<ResolvedSource> resolve(Track track) async {
    requested.add(track.id);
    resolveCount++;
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    final held = manual[track.id];
    if (held != null) return held.future;
    return ResolvedSource(uri: Uri.parse('https://cdn.test/${track.id}.mp3'));
  }
}

/// 假音频焦点管理器：通过 [emit] 手动注入焦点事件。
class FakeAudioFocusManager implements AudioFocusManager {
  final StreamController<AudioFocusEvent> _controller = StreamController<AudioFocusEvent>.broadcast();
  int configureCount = 0;
  bool isDisposed = false;

  @override
  Stream<AudioFocusEvent> get events => _controller.stream;

  @override
  Future<void> configure() async {
    configureCount++;
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
    await _controller.close();
  }

  void emit(AudioFocusEvent event) => _controller.add(event);
}

Track onlineTrack(String id) {
  return Track(
    id: id,
    title: '歌曲$id',
    artist: '歌手$id',
    album: '专辑$id',
    durationMs: 180000,
    source: TrackSource.online,
    coverUrl: 'https://img.test/$id.jpg',
  );
}

Track localTrack(String id, {String? filePath}) {
  return Track(
    id: id,
    title: '本地$id',
    artist: '本地歌手',
    album: '本地专辑',
    durationMs: 200000,
    source: TrackSource.local,
    filePath: filePath,
  );
}

/// 让所有 microtask 与零时长事件（如 unawaited(Future(...))）执行完毕。
Future<void> flush([int turns = 10]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 轮询等待条件成立，用于真实文件 IO 等无法仅靠微任务冲刷完成的异步操作。
Future<void> waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
  Duration step = const Duration(milliseconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(step);
  }
}
