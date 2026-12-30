import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/local/kv_store.dart';
import '../data/models/track.dart';

enum PlayMode {
  order,
  shuffle,
  repeatOne;

  String get label {
    switch (this) {
      case PlayMode.order:
        return '顺序播放';
      case PlayMode.shuffle:
        return '随机播放';
      case PlayMode.repeatOne:
        return '单曲循环';
    }
  }
}

/// 状态层 ChangeNotifier 之一：播放队列（队列列表、当前索引、播放模式）。
class PlayQueueNotifier extends ChangeNotifier {
  PlayQueueNotifier({required KeyValueStorage storage}) : _storage = storage;

  static const String _storageKey = 'queue_state';

  final KeyValueStorage _storage;

  List<Track> _items = const [];
  int _currentIndex = -1;
  PlayMode _mode = PlayMode.order;

  List<Track> get items => _items;
  int get currentIndex => _currentIndex;
  PlayMode get mode => _mode;
  bool get hasQueue => _items.isNotEmpty;

  Track? get currentTrack {
    if (_currentIndex < 0 || _currentIndex >= _items.length) return null;
    return _items[_currentIndex];
  }

  /// 冷启动恢复队列（表 6-1：播放队列用于冷启动恢复队列）。
  Future<void> restore() async {
    final json = await _storage.getJson(_storageKey);
    if (json == null) return;
    try {
      final items = <Track>[];
      final rawItems = json['items'];
      if (rawItems is List) {
        for (final item in rawItems) {
          if (item is Map) items.add(Track.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      final rawIndex = (json['index'] as num?)?.toInt() ?? -1;
      final modeName = json['mode'] as String?;
      _items = List.unmodifiable(items);
      if (_items.isEmpty) {
        _currentIndex = -1;
      } else if (rawIndex >= 0 && rawIndex < _items.length) {
        _currentIndex = rawIndex;
      } else {
        _currentIndex = 0;
      }
      _mode = PlayMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => PlayMode.order,
      );
      notifyListeners();
    } catch (_) {
      // 快照损坏时保持空队列。
    }
  }

  void replaceQueue(List<Track> tracks, {int startIndex = 0}) {
    _items = List.unmodifiable(tracks);
    if (_items.isEmpty) {
      _currentIndex = -1;
    } else if (startIndex >= 0 && startIndex < _items.length) {
      _currentIndex = startIndex;
    } else {
      _currentIndex = 0;
    }
    notifyListeners();
    _persist();
  }

  void setCurrentIndex(int index) {
    if (index < 0 || index >= _items.length || index == _currentIndex) return;
    _currentIndex = index;
    notifyListeners();
    _persist();
  }

  void setMode(PlayMode mode) {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    _persist();
  }

  void appendTracks(List<Track> tracks) {
    if (tracks.isEmpty) return;
    _items = List.unmodifiable([..._items, ...tracks]);
    if (_currentIndex < 0) _currentIndex = 0;
    notifyListeners();
    _persist();
  }

  /// 移除指定下标的队列项；返回被移除的是否为当前曲目。
  bool removeAt(int index) {
    if (index < 0 || index >= _items.length) return false;
    final removedCurrent = index == _currentIndex;
    final next = [..._items]..removeAt(index);
    _items = List.unmodifiable(next);
    if (next.isEmpty) {
      _currentIndex = -1;
    } else if (index < _currentIndex) {
      _currentIndex = _currentIndex - 1;
    } else if (removedCurrent) {
      _currentIndex = _currentIndex >= next.length ? next.length - 1 : _currentIndex;
    }
    notifyListeners();
    _persist();
    return removedCurrent;
  }

  void clear() {
    if (_items.isEmpty && _currentIndex == -1) return;
    _items = const [];
    _currentIndex = -1;
    notifyListeners();
    _persist();
  }

  /// 计算下一曲下标：顺序模式到末尾返回 null；单曲循环仅自动切歌时停留当前；
  /// 随机模式避免连续重复当前曲目。
  int? nextIndex({bool userInitiated = false, Random? random}) {
    if (_items.isEmpty) return null;
    if (_mode == PlayMode.repeatOne && !userInitiated) return _currentIndex;
    if (_mode == PlayMode.shuffle) {
      if (_items.length == 1) return 0;
      final rnd = random ?? Random();
      var candidate = _currentIndex;
      while (candidate == _currentIndex) {
        candidate = rnd.nextInt(_items.length);
      }
      return candidate;
    }
    final next = _currentIndex + 1;
    if (next < _items.length) return next;
    return null;
  }

  int? previousIndex() {
    if (_items.isEmpty) return null;
    final prev = _currentIndex - 1;
    if (prev < 0 || prev >= _items.length) return null;
    return prev;
  }

  void _persist() {
    final payload = {
      'items': [for (final t in _items) t.toJson()],
      'index': _currentIndex,
      'mode': _mode.name,
    };
    unawaited(
      Future<void>(() async {
        try {
          await _storage.setJson(_storageKey, payload);
        } catch (_) {
          // 队列持久化失败不影响播放。
        }
      }),
    );
  }
}
