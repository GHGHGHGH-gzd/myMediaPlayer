import 'playlist.dart';
import 'track.dart';

/// IF-01 令牌响应。
class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresAt;

  bool isExpired(int nowMs) => expiresAt > 0 && nowMs >= expiresAt - 30000;

  Map<String, Object?> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt,
      };

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    return AuthTokens(
      accessToken: json['access_token'] as String? ?? json['accessToken'] as String? ?? '',
      refreshToken: json['refresh_token'] as String? ?? json['refreshToken'] as String? ?? '',
      expiresAt: (json['expires_at'] as num?)?.toInt() ??
          ((json['expires_in'] as num?)?.toInt() != null
              ? DateTime.now().millisecondsSinceEpoch + (json['expires_in'] as num).toInt() * 1000
              : 0),
    );
  }
}

/// IF-03 歌单详情（含曲目）。
class PlaylistDetail {
  const PlaylistDetail({required this.playlist, required this.tracks});

  final Playlist playlist;
  final List<Track> tracks;
}

/// IF-04 播放地址 / 音源信息。
class TrackSourceInfo {
  const TrackSourceInfo({
    required this.url,
    this.expireAt = 0,
    this.cacheTtlMs = 0,
    this.bitrate,
    this.sizeBytes,
  });

  final String url;
  final int expireAt;
  final int cacheTtlMs;
  final int? bitrate;
  final int? sizeBytes;

  factory TrackSourceInfo.fromJson(Map<String, dynamic> json) {
    return TrackSourceInfo(
      url: (json['url'] as String?) ?? '',
      expireAt: (json['expireAt'] as num?)?.toInt() ?? 0,
      cacheTtlMs: (json['cacheTtlMs'] as num?)?.toInt() ?? 0,
      bitrate: (json['bitrate'] as num?)?.toInt(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
    );
  }
}

/// IF-06 在线搜索聚合结果。
class OnlineSearchResult {
  const OnlineSearchResult({required this.tracks, required this.playlists});

  final List<Track> tracks;
  final List<Playlist> playlists;

  static const empty = OnlineSearchResult(tracks: [], playlists: []);
}
