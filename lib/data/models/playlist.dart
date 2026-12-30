enum PlaylistSource {
  online,
  user;

  static PlaylistSource parse(Object? value) {
    return value == 'user' ? PlaylistSource.user : PlaylistSource.online;
  }
}

/// 歌单实体（表 6-1）：在线歌单广场 / 自建歌单。
class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.source,
    this.coverUrl,
    this.description = '',
    this.trackCount = 0,
    this.updatedAt = 0,
  });

  final String id;
  final String name;
  final PlaylistSource source;
  final String? coverUrl;
  final String description;
  final int trackCount;
  final int updatedAt;

  bool get isUserPlaylist => source == PlaylistSource.user;

  Playlist copyWith({
    String? name,
    String? coverUrl,
    String? description,
    int? trackCount,
    int? updatedAt,
  }) {
    return Playlist(
      id: id,
      name: name ?? this.name,
      source: source,
      coverUrl: coverUrl ?? this.coverUrl,
      description: description ?? this.description,
      trackCount: trackCount ?? this.trackCount,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'name': name,
      'source': source.name,
      'cover_url': coverUrl,
      'description': description,
      'track_count': trackCount,
      'updated_at': updatedAt,
    };
  }

  factory Playlist.fromDbMap(Map<String, Object?> map) {
    return Playlist(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      source: PlaylistSource.parse(map['source']),
      coverUrl: map['cover_url'] as String?,
      description: (map['description'] as String?) ?? '',
      trackCount: (map['track_count'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  factory Playlist.fromJson(Map<String, dynamic> json, {PlaylistSource source = PlaylistSource.online}) {
    return Playlist(
      id: json['id'].toString(),
      name: (json['name'] as String?) ?? '',
      source: source,
      coverUrl: json['coverUrl'] as String?,
      description: (json['description'] as String?) ?? '',
      trackCount: (json['trackCount'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Playlist &&
        other.id == id &&
        other.name == name &&
        other.source == source &&
        other.coverUrl == coverUrl &&
        other.description == description &&
        other.trackCount == trackCount &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(id, name, source, coverUrl, description, trackCount, updatedAt);
}
