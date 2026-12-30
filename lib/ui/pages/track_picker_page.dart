import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../data/remote/error_mapper.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/empty_state.dart';
import '../widgets/feedback.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/search_input.dart';

/// 曲目选择页：从本地曲库或我的收藏中多选曲目添加到指定歌单。
class TrackPickerPage extends StatefulWidget {
  const TrackPickerPage({super.key, required this.playlistId, this.playlistName});

  final String playlistId;
  final String? playlistName;

  @override
  State<TrackPickerPage> createState() => _TrackPickerPageState();
}

class _TrackPickerPageState extends State<TrackPickerPage> {
  final TextEditingController _controller = TextEditingController();
  final Set<String> _selected = {};
  final Map<String, Track> _selectedTracks = {};
  List<Track>? _localTracks;
  String _query = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocal());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadLocal() async {
    List<Track> tracks;
    try {
      tracks = await context.read<AppDependencies>().trackDao.localTracks();
    } catch (_) {
      tracks = const [];
    }
    if (!mounted) return;
    setState(() => _localTracks = tracks);
  }

  List<Track> _filter(List<Track> source) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return source;
    return [
      for (final t in source)
        if (t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q) ||
            t.album.toLowerCase().contains(q))
          t,
    ];
  }

  void _toggle(Track track) {
    setState(() {
      if (_selected.contains(track.id)) {
        _selected.remove(track.id);
        _selectedTracks.remove(track.id);
      } else {
        _selected.add(track.id);
        _selectedTracks[track.id] = track;
      }
    });
  }

  Future<void> _submit() async {
    if (_selected.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await context
          .read<UserPlaylistNotifier>()
          .addTracksToPlaylist(widget.playlistId, _selectedTracks.values.toList());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnack(context, ErrorMapper.messageOf(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.playlistName == null ? '添加曲目' : '添加到「${widget.playlistName}」';
    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SearchInput(
                controller: _controller,
                hintText: '筛选歌曲、歌手、专辑',
                onChanged: (value) => setState(() => _query = value),
                onClear: () {
                  _controller.clear();
                  setState(() => _query = '');
                },
              ),
            ),
            const TabBar(
              tabs: [Tab(text: '本地曲库'), Tab(text: '我的收藏')],
            ),
            Expanded(
              child: TabBarView(
                children: [_buildLocalTab(), _buildFavoritesTab()],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _selected.isEmpty ? '请选择要添加的曲目' : '已选 ${_selected.length} 首',
                        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _selected.isEmpty || _saving ? null : _submit,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(_saving ? '添加中…' : '添加'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocalTab() {
    final tracks = _localTracks;
    if (tracks == null) return const LoadingView(label: '正在加载本地曲库…');
    if (tracks.isEmpty) {
      return const EmptyState(
        icon: Icons.library_music_outlined,
        title: '本地曲库为空',
        message: '请先在「曲库」页授权并扫描本地音乐',
      );
    }
    final filtered = _filter(tracks);
    if (filtered.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: '没有匹配的曲目',
        message: '换个关键词试试',
      );
    }
    return ListView.builder(
      itemExtent: 64,
      itemCount: filtered.length,
      itemBuilder: (context, index) => _buildRow(filtered[index]),
    );
  }

  Widget _buildFavoritesTab() {
    return Selector<UserPlaylistNotifier, List<Track>>(
      selector: (_, u) => u.favorites,
      builder: (context, favorites, _) {
        if (favorites.isEmpty) {
          return const EmptyState(
            icon: Icons.favorite_border_rounded,
            title: '还没有收藏的曲目',
            message: '在曲目上点击爱心即可收藏',
          );
        }
        final filtered = _filter(favorites);
        if (filtered.isEmpty) {
          return const EmptyState(
            icon: Icons.search_off_rounded,
            title: '没有匹配的收藏曲目',
            message: '换个关键词试试',
          );
        }
        return ListView.builder(
          itemExtent: 64,
          itemCount: filtered.length,
          itemBuilder: (context, index) => _buildRow(filtered[index]),
        );
      },
    );
  }

  Widget _buildRow(Track track) {
    final selected = _selected.contains(track.id);
    return ListTile(
      dense: true,
      onTap: () => _toggle(track),
      leading: Checkbox(
        value: selected,
        onChanged: (_) => _toggle(track),
      ),
      title: Text(
        track.title.isEmpty ? '未知曲目' : track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14),
      ),
      subtitle: Text(
        '${track.displayArtist} · ${track.displayAlbum}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
    );
  }
}
