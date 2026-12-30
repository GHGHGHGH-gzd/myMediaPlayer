import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_bootstrap.dart';
import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../data/remote/error_mapper.dart';
import '../../services/audio/playback_coordinator.dart';
import '../widgets/cover_art.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/track_tile.dart';

/// 专辑详情：展示某张本地专辑的全部曲目，支持播放全部。
class AlbumDetailPage extends StatefulWidget {
  const AlbumDetailPage({super.key, required this.album, required this.artist});

  final String album;
  final String artist;

  @override
  State<AlbumDetailPage> createState() => _AlbumDetailPageState();
}

class _AlbumDetailPageState extends State<AlbumDetailPage> {
  List<Track>? _tracks;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final tracks = await context
          .read<AppDependencies>()
          .trackDao
          .tracksByAlbum(widget.album, widget.artist);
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

  void _retry() {
    setState(() {
      _tracks = null;
      _error = null;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final albumName = widget.album.trim().isEmpty ? '未知专辑' : widget.album;
    final artistName = widget.artist.trim().isEmpty ? '未知歌手' : widget.artist;
    return Scaffold(
      appBar: AppBar(title: Text(albumName, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Builder(
        builder: (context) {
          if (_error != null && _tracks == null) {
            return ErrorRetryView(message: _error!, onRetry: _retry);
          }
          final tracks = _tracks;
          if (tracks == null) return const LoadingView();
          if (tracks.isEmpty) {
            return const EmptyState(
              icon: Icons.album_outlined,
              title: '没有找到该专辑的本地曲目',
              message: '曲目可能已被移除，返回曲库重新扫描后再试',
            );
          }
          final coordinator = context.read<PlaybackCoordinator>();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    CoverArt(seedText: widget.album, size: 64, radius: 14),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            albumName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$artistName · ${tracks.length} 首',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => coordinator.playTracks(tracks),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('播放全部'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemExtent: TrackTile.height,
                  itemCount: tracks.length,
                  itemBuilder: (context, index) => TrackTile(
                    track: tracks[index],
                    onTap: () => coordinator.playTracks(tracks, startIndex: index),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
