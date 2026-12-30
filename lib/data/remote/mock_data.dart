import '../models/playlist.dart';
import '../models/track.dart';

class _Seed {
  const _Seed(this.id, this.title, this.artist, this.album, this.durationMs);

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
}

class _PlaylistSeed {
  const _PlaylistSeed(this.id, this.name, this.description, this.trackIds);

  final String id;
  final String name;
  final String description;
  final List<String> trackIds;
}

/// 内置示例数据：为 8 个 REST 接口提供确定性的演示响应（Mock 模式）。
/// 说明：需求文档未提供后端契约与真实歌单数据（Q-01），此处歌曲、歌手与歌词均为虚构示例。
class MockData {
  MockData._();

  static const List<_Seed> _seeds = [
    // 「清晨序曲」
    _Seed('t_1001', '晨雾里的风', '苏晚晴', '晨光集', 214000),
    _Seed('t_1002', '七点钟的街', '陈屿', '城市清晨', 198000),
    _Seed('t_1003', '第一缕阳光', '林深', '晨光集', 226000),
    _Seed('t_1004', '咖啡与窗台', '苏晚晴', '慢时光', 205000),
    _Seed('t_1005', '出发之前', '江迟', '城市清晨', 231000),
    _Seed('t_1006', '云层之上', '白鹿乐队', '飞行日记', 248000),
    // 「深夜电台」
    _Seed('t_2001', '夜航船', '顾清和', '夜行记', 262000),
    _Seed('t_2002', '星星落下时', '温言', '夜行记', 238000),
    _Seed('t_2003', '雨后的小巷', '苏晚晴', '慢时光', 219000),
    _Seed('t_2004', '写给月亮', '顾清和', '夜行记', 275000),
    _Seed('t_2005', '晚安，城市', '陈屿', '城市清晨', 243000),
    _Seed('t_2006', '潮汐', '白鹿乐队', '飞行日记', 256000),
    // 「专注工作」
    _Seed('t_3001', '纸页之间', '墨白', '静室', 302000),
    _Seed('t_3002', '午后书房', '墨白', '静室', 289000),
    _Seed('t_3003', '木纹', '山岚', '器乐集', 264000),
    _Seed('t_3004', '专注时刻', '墨白', '静室', 318000),
    _Seed('t_3005', '窗外的树影', '山岚', '器乐集', 277000),
    // 「城市漫游」
    _Seed('t_4001', '霓虹单车', '江迟', '漫游手册', 216000),
    _Seed('t_4002', '旧唱片行', '陈屿', '漫游手册', 228000),
    _Seed('t_4003', '地铁三号线', '江迟', '城市清晨', 203000),
    _Seed('t_4004', '天台电影院', '白鹿乐队', '漫游手册', 241000),
    // 「午后散步」
    _Seed('t_5001', '微风吹过的坡道', '温言', '散步日', 232000),
    _Seed('t_5002', '树荫下', '温言', '散步日', 208000),
    _Seed('t_5003', '一只猫的午后', '苏晚晴', '慢时光', 195000),
    _Seed('t_5004', '慢慢走', '林深', '散步日', 224000),
    // 「钢琴独白」
    _Seed('t_6001', '独白', '顾清和', '黑白之间', 294000),
    _Seed('t_6002', '雨滴练习曲', '顾清和', '黑白之间', 268000),
    _Seed('t_6003', '远方的信', '林深', '黑白之间', 301000),
    _Seed('t_6004', '琴键上的光', '墨白', '黑白之间', 286000),
  ];

  static const List<_PlaylistSeed> _playlistSeeds = [
    _PlaylistSeed('pl_morning', '清晨序曲', '轻快明亮的旋律，唤醒全新的一天', [
      't_1001', 't_1002', 't_1003', 't_1004', 't_1005', 't_1006',
    ]),
    _PlaylistSeed('pl_night', '深夜电台', '舒缓治愈，陪你度过安静的夜晚', [
      't_2001', 't_2002', 't_2003', 't_2004', 't_2005', 't_2006',
    ]),
    _PlaylistSeed('pl_focus', '专注工作', '无人声纯器乐，陪你进入深度专注', [
      't_3001', 't_3002', 't_3003', 't_3004', 't_3005',
    ]),
    _PlaylistSeed('pl_city', '城市漫游', '复古律动与城市节拍', [
      't_4001', 't_4002', 't_4003', 't_4004',
    ]),
    _PlaylistSeed('pl_walk', '午后散步', '慵懒午后的散步歌单', [
      't_5001', 't_5002', 't_5003', 't_5004',
    ]),
    _PlaylistSeed('pl_piano', '钢琴独白', '钢琴与叙事，写给安静的时刻', [
      't_6001', 't_6002', 't_6003', 't_6004',
    ]),
  ];

  static final List<Track> tracks = [
    for (final seed in _seeds)
      Track(
        id: seed.id,
        title: seed.title,
        artist: seed.artist,
        album: seed.album,
        durationMs: seed.durationMs,
        source: TrackSource.online,
        coverUrl: coverUrlFor(seed.id),
      ),
  ];

  static final Map<String, Track> _trackById = {for (final t in tracks) t.id: t};

  static final List<Playlist> playlists = [
    for (final seed in _playlistSeeds)
      Playlist(
        id: seed.id,
        name: seed.name,
        source: PlaylistSource.online,
        coverUrl: coverUrlFor(seed.id),
        description: seed.description,
        trackCount: seed.trackIds.length,
      ),
  ];

  static final Map<String, Playlist> _playlistById = {for (final p in playlists) p.id: p};
  static final Map<String, List<String>> _playlistTrackIds = {
    for (final seed in _playlistSeeds) seed.id: seed.trackIds,
  };

  static String coverUrlFor(String id) => 'https://picsum.photos/seed/muse-$id/400/400';

  /// 公开示例音频源（SoundHelix 示例 mp3），仅用于在线播放演示。
  static String audioUrlFor(String trackId) {
    final index = tracks.indexWhere((t) => t.id == trackId);
    final song = ((index < 0 ? trackId.hashCode.abs() : index) % 16) + 1;
    return 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-$song.mp3';
  }

  static Track? trackById(String id) => _trackById[id];

  static Playlist? playlistById(String id) => _playlistById[id];

  static List<Track> tracksOfPlaylist(String playlistId) {
    final ids = _playlistTrackIds[playlistId] ?? const <String>[];
    return [
      for (final id in ids)
        if (_trackById[id] != null) _trackById[id]!,
    ];
  }

  static List<Track> searchTracks(String keyword) {
    final q = keyword.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return tracks
        .where((t) =>
            t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q) ||
            t.album.toLowerCase().contains(q))
        .take(20)
        .toList();
  }

  static List<Playlist> searchPlaylists(String keyword) {
    final q = keyword.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return playlists
        .where((p) =>
            p.name.toLowerCase().contains(q) || p.description.toLowerCase().contains(q))
        .take(10)
        .toList();
  }

  static const List<String> _lyricPool = [
    '风从窗外经过',
    '把清晨轻轻叫醒',
    '阳光落在琴弦上',
    '影子在地板上跳舞',
    '把心事写进旋律',
    '让节拍带走疲惫',
    '城市的灯一盏盏亮起',
    '晚风捎来远处的歌',
    '时间在指尖慢慢流淌',
    '我们在歌声里相遇',
    '雨点敲打着屋檐',
    '像一段温柔的间奏',
    '把回忆折成纸船',
    '顺流漂向夜的深处',
    '星星在天空写诗',
    '月光铺满了归途',
    '别怕前路漫长',
    '音乐会替我们记得',
    '脚步跟着节拍轻晃',
    '这一刻只属于此刻',
    '云散开的时候',
    '风也学会了歌唱',
    '把耳朵交给旋律',
    '让心慢慢安静下来',
  ];

  /// 生成示例 LRC 歌词（每行 5 秒，按曲目错开起始句）。
  static String lyricFor(String trackId) {
    final track = trackById(trackId);
    final index = tracks.indexWhere((t) => t.id == trackId);
    if (track == null || index < 0) return '';
    final buffer = StringBuffer()
      ..writeln('[ti:${track.title}]')
      ..writeln('[ar:${track.artist}]')
      ..writeln('[al:${track.album}]')
      ..writeln('[00:00.00]《${track.title}》 - ${track.artist}');
    const stepSeconds = 5;
    final lineCount = (track.durationMs / 1000 / stepSeconds).floor().clamp(1, 40);
    for (var i = 0; i < lineCount; i++) {
      final seconds = (i + 1) * stepSeconds;
      final minute = (seconds ~/ 60).toString().padLeft(2, '0');
      final second = (seconds % 60).toString().padLeft(2, '0');
      final text = _lyricPool[(index * 3 + i) % _lyricPool.length];
      buffer.writeln('[$minute:$second.00]$text');
    }
    return buffer.toString();
  }
}
