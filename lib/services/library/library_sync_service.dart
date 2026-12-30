import 'dart:async';

import '../../data/local/kv_store.dart';
import '../../data/local/track_dao.dart';
import '../../data/models/track.dart';
import '../media/media_gateway.dart';

class LibraryScanResult {
  const LibraryScanResult({
    required this.added,
    required this.updated,
    required this.removed,
    required this.total,
    this.permissionDenied = false,
  });

  final int added;
  final int updated;
  final int removed;
  final int total;
  final bool permissionDenied;

  static const empty = LibraryScanResult(added: 0, updated: 0, removed: 0, total: 0);
}

/// 本地曲库同步服务（FR-01）：调用原生 MediaStore 查询设备音频，
/// 与 sqflite 中已有索引做增量比对（新增 / 修改 / 删除），分批写入。
class LibrarySyncService {
  LibrarySyncService({
    required MediaGateway gateway,
    required TrackDao trackDao,
    required KeyValueStorage storage,
    DateTime Function()? clock,
  })  : _gateway = gateway,
        _trackDao = trackDao,
        _storage = storage,
        _clock = clock ?? DateTime.now;

  static const String lastScanAtKey = 'last_scan_at';

  final MediaGateway _gateway;
  final TrackDao _trackDao;
  final KeyValueStorage _storage;
  final DateTime Function() _clock;

  bool _scanning = false;

  Future<LibraryScanResult> scan({bool requestPermission = false}) async {
    if (_scanning) return LibraryScanResult.empty;
    _scanning = true;
    try {
      var granted = await _gateway.checkAudioPermission();
      if (!granted && requestPermission) {
        granted = await _gateway.requestAudioPermission();
      }
      if (!granted) {
        return LibraryScanResult(
          added: 0,
          updated: 0,
          removed: 0,
          total: await _trackDao.countLocalTracks(),
          permissionDenied: true,
        );
      }

      final deviceAudio = await _gateway.queryDeviceAudio();
      final existing = await _trackDao.localFingerprints();

      final changed = <Track>[];
      final seenIds = <String>{};
      var added = 0;
      var updated = 0;

      for (final audio in deviceAudio) {
        if (audio.filePath.isEmpty) continue;
        final track = Track(
          id: 'local_${audio.mediaId}',
          title: audio.title.trim().isEmpty ? '未知曲目' : audio.title,
          artist: audio.artist,
          album: audio.album,
          durationMs: audio.durationMs,
          source: TrackSource.local,
          filePath: audio.filePath,
          mediaId: audio.mediaId,
          dateModified: audio.dateModified,
          sizeBytes: audio.sizeBytes,
        );
        if (!seenIds.add(track.id)) continue;
        final fingerprint = existing[track.id];
        if (fingerprint == null) {
          added++;
          changed.add(track);
        } else if (fingerprint.$1 != audio.dateModified || fingerprint.$2 != audio.sizeBytes) {
          updated++;
          changed.add(track);
        }
      }

      final removedIds = [
        for (final id in existing.keys)
          if (!seenIds.contains(id)) id,
      ];

      if (changed.isNotEmpty) await _trackDao.upsertAll(changed);
      if (removedIds.isNotEmpty) await _trackDao.deleteLocalTracks(removedIds);
      await _storage.setInt(lastScanAtKey, _clock().millisecondsSinceEpoch);

      final total = await _trackDao.countLocalTracks();
      return LibraryScanResult(
        added: added,
        updated: updated,
        removed: removedIds.length,
        total: total,
      );
    } finally {
      _scanning = false;
    }
  }

  Future<int?> lastScanAt() => _storage.getInt(lastScanAtKey);
}
