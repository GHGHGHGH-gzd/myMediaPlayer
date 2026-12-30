import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/models/playlist.dart';
import '../../data/models/track.dart';
import '../../data/remote/error_mapper.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/user_playlist_notifier.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/cover_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/feedback.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/track_tile.dart';
import 'track_picker_page.dart';

/// 歌单编辑页（FR-14）：重命名、删除、添加 / 移出曲目、播放全部。
class PlaylistEditPage extends StatefulWidget {
  const PlaylistEditPage({super.key, required this.playlistId, required this.initial});

  final String playlistId;
  final Playlist initial;

  @override
  State<PlaylistEditPage> createState() => _PlaylistEditPageState();
}

class _PlaylistEditPageState extends State<PlaylistEditPage> {
  late Playlist? _playlist = widget.initial;
  List<Track>? _tracks;
  String? _error;
  UserPlaylistNotifier? _notifier;
  int _loadedTrackCount = -1;
  int _loadedUpdatedAt = -1;
  bool _popping = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final notifier = context.read<UserPlaylistNotifier>();
    if (_notifier != notifier) {
      _notifier?.removeListener(_onUserDataChanged);
      _notifier = notifier;
      notifier.addListener(_onUserDataChanged);
      final match = notifier.playlists.where((p) => p.id == widget.playlistId);
      _playlist = match.isEmpty ? widget.initial : match.first;
      unawaited(_loadTracks());
    }
  }

  @override
  void dispose() {
    _notifier?.removeListener(_onUserDataChanged);
    super.dispose();
  }

  void _onUserDataChanged() {
    if (!mounted) return;
    final notifier = _notifier;
    if (notifier == null) return;
    final match = notifier.playlists.where((p) => p.id == widget.playlistId);
    if (match.isEmpty) {
      // 歌单已被删除（可能来自本页，也可能来自其它入口）。
      if (!_popping) {
        _popping = true;
        Navigator.of(context).maybePop();
      }
      return;
    }
    final updated = match.first;
    final needsReload =
        updated.trackCount != _loadedTrackCount || updated.updatedAt != _loadedUpdatedAt;
    setState(() => _playlist = updated);
    if (needsReload) unawaited(_loadTracks());
  }

  Future<void> _loadTracks() async {
    final playlist = _playlist;
    if (playlist != null) {
      _loadedTrackCount = playlist.trackCount;
      _loadedUpdatedAt = playlist.updatedAt;
    }
    try {
      final tracks = await context
          .read<AppDependencies>()
          .userPlaylistRepository
          .playlistTracks(widget.playlistId);
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = ErrorMapper.messageOf(error));
    }
  }

  Future<void> _rename() async {
    final playlist = _playlist;
    if (playlist == null) return;
    final name = await showNameInputDialog(
      context,
      title: '重命名歌单',
      initialValue: playlist.name,
      hintText: '歌单名称',
    );
    if (name == null || !mounted) return;
    if (name == playlist.name) return;
    await context.read<UserPlaylistNotifier>().renamePlaylist(widget.playlistId, name);
    if (mounted) showAppSnack(context, '已重命名为「$name」');
  }

  Future<void> _delete() async {
    final playlist = _playlist;
    if (playlist == null || _popping) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '删除歌单',
      content: '确定删除歌单「${playlist.name}」吗？歌单内的曲目不会被删除。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _popping = true;
    await context.read<UserPlaylistNotifier>().deletePlaylist(widget.playlistId);
    if (!mounted) return;
    showAppSnack(context, '已删除歌单「${playlist.name}」');
    Navigator.of(context).maybePop();
  }

  Future<void> _addTracks() async {
    final playlist = _playlist;
    if (playlist == null) return;
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TrackPickerPage(playlistId: widget.playlistId, playlistName: playlist.name),
      ),
    );
    if (added == true && mounted) {
      unawaited(_loadTracks());
      showAppSnack(context, '已添加到歌单');
    }
  }

  Future<void> _removeTrack(Track track) async {
    await context.read<UserPlaylistNotifier>().removeTrackFromPlaylist(widget.playlistId, track.id);
    if (!mounted) return;
    showAppSnack(context, '已移出歌单');
  }

  @override
  Widget build(BuildContext context) {
    final playlist = _playlist;
    if (playlist == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final tracks = _tracks;
    final coordinator = context.read<PlaybackCoordinator>();
    return Scaffold(
      appBar: AppBar(
        title: Text(playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '重命名',
            icon: const Icon(Icons.edit_rounded, size: 20),
            onPressed: _rename,
          ),
          IconButton(
            tooltip: '删除歌单',
            icon: const Icon(Icons.delete_outline_rounded, size: 22),
            onPressed: _delete,
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _buildHeader(playlist, tracks?.length ?? playlist.trackCount, tracks, coordinator),
          ),
          if (_error != null)
            SliverToBoxAdapter(
              child: ErrorRetryView(
                compact: true,
                message: _error!,
                onRetry: () => unawaited(_loadTracks()),
              ),
            ),
          if (tracks == null)
            const SliverFillRemaining(hasScrollBody: false, child: LoadingView())
          else if (tracks.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.music_note_outlined,
                title: '歌单还是空的',
                message: '点击上方「添加曲目」，从本地曲库或收藏中挑选歌曲',
              ),
            )
          else
            SliverFixedExtentList(
              itemExtent: TrackTile.height,
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final track = tracks[index];
                  return TrackTile(
                    track: track,
                    showFavorite: false,
                    showMore: false,
                    onTap: () => coordinator.playTracks(tracks, startIndex: index),
                    trailing: IconButton(
                      tooltip: '移出歌单',
                      icon: const Icon(
                        Icons.remove_circle_outline_rounded,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      onPressed: () => _removeTrack(track),
                    ),
                  );
                },
                childCount: tracks.length,
                addAutomaticKeepAlives: false,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _buildHeader(
    Playlist playlist,
    int trackCount,
    List<Track>? tracks,
    PlaybackCoordinator coordinator,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CoverArt(seedText: playlist.id, size: 92, radius: 16),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$trackCount 首歌曲 · 更新于 ${formatDateTime(playlist.updatedAt)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: tracks == null || tracks.isEmpty
                      ? null
                      : () => coordinator.playTracks(tracks, startIndex: 0),
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text('播放全部'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _addTracks,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('添加曲目'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
