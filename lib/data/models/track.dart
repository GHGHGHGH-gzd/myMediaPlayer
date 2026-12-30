enum TrackSource {
  local,
  online;

  static TrackSource parse(Object? value) {
    return value == 'local' ? TrackSource.local : TrackSource.online;
  }
}

/// 曲目实体，对应本地索引表 tracks（FR-01、表 6-1）。
class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.source,
    this.filePath,
    this.coverUrl,
    this.mediaId,
    this.dateModified,
    this.sizeBytes,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final TrackSource source;
  final String? filePath;
  final String? coverUrl;
  final int? mediaId;
  final int? dateModified;
  final int? sizeBytes;

  bool get isLocal => source == TrackSource.local;
  bool get isOnline => source == TrackSource.online;

  String get displayArtist => artist.trim().isEmpty ? '未知歌手' : artist;
  String get displayAlbum => album.trim().isEmpty ? '未知专辑' : album;

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    TrackSource? source,
    String? filePath,
    String? coverUrl,
    int? mediaId,
    int? dateModified,
    int? sizeBytes,
  }) {
    return Track(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      source: source ?? this.source,
      filePath: filePath ?? this.filePath,
      coverUrl: coverUrl ?? this.coverUrl,
      mediaId: mediaId ?? this.mediaId,
      dateModified: dateModified ?? this.dateModified,
      sizeBytes: sizeBytes ?? this.sizeBytes,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'duration_ms': durationMs,
      'file_path': filePath,
      'source': source.name,
      'cover_url': coverUrl,
      'media_id': mediaId,
      'date_modified': dateModified,
      'size_bytes': sizeBytes,
    };
  }

  factory Track.fromDbMap(Map<String, Object?> map) {
    return Track(
      id: map['id'] as String,
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      durationMs: (map['duration_ms'] as num?)?.toInt() ?? 0,
      filePath: map['file_path'] as String?,
      source: TrackSource.parse(map['source']),
      coverUrl: map['cover_url'] as String?,
      mediaId: (map['media_id'] as num?)?.toInt(),
      dateModified: (map['date_modified'] as num?)?.toInt(),
      sizeBytes: (map['size_bytes'] as num?)?.toInt(),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'durationMs': durationMs,
      'filePath': filePath,
      'source': source.name,
      'coverUrl': coverUrl,
      'mediaId': mediaId,
      'dateModified': dateModified,
      'sizeBytes': sizeBytes,
    };
  }

  factory Track.fromJson(Map<String, dynamic> json) {
    return Track(
      id: json['id'].toString(),
      title: (json['title'] as String?) ?? '',
      artist: (json['artist'] as String?) ?? '',
      album: (json['album'] as String?) ?? '',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      filePath: json['filePath'] as String?,
      source: TrackSource.parse(json['source']),
      coverUrl: json['coverUrl'] as String?,
      mediaId: (json['mediaId'] as num?)?.toInt(),
      dateModified: (json['dateModified'] as num?)?.toInt(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Track &&
        other.id == id &&
        other.title == title &&
        other.artist == artist &&
        other.album == album &&
        other.durationMs == durationMs &&
        other.source == source &&
        other.filePath == filePath &&
        other.coverUrl == coverUrl;
  }

  @override
  int get hashCode => Object.hash(id, title, artist, album, durationMs, source, filePath, coverUrl);

  @override
  String toString() => 'Track($id, $title - $artist)';
}
