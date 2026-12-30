import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../data/models/track.dart';
import '../../state/playback_state_notifier.dart';
import '../widgets/cover_art.dart';
import '../widgets/lyric_view.dart';
import '../widgets/player_controls.dart';
import '../widgets/player_progress_bar.dart';
import 'queue_sheet.dart';

/// 歌词页：顶部迷你曲目信息 + 逐行高亮歌词 + 底部播控。
class LyricsPage extends StatelessWidget {
  const LyricsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2A1B4D), AppColors.background],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回',
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Expanded(
                      child: Text(
                        '歌词',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      tooltip: '播放队列',
                      icon: const Icon(Icons.queue_music_rounded),
                      onPressed: () => showQueueSheet(context),
                    ),
                  ],
                ),
              ),
              Selector<PlaybackStateNotifier, ({Track? track})>(
                selector: (_, s) => (track: s.currentTrack),
                builder: (context, data, _) {
                  final track = data.track;
                  if (track == null) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                      child: Row(
                        children: [
                          CoverArt(size: 48, radius: 12),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '暂无播放曲目',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                    child: Row(
                      children: [
                        CoverArt(
                          imageUrl: track.coverUrl,
                          size: 48,
                          radius: 12,
                          seedText: track.id,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title.isEmpty ? '未知曲目' : track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                track.displayArtist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Expanded(child: LyricView()),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlayerProgressBar(),
                    SizedBox(height: 4),
                    PlayerControls(),
                    SizedBox(height: 4),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
