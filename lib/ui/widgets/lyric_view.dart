import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../data/models/lyrics.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/playback_state_notifier.dart';

class _LyricData {
  const _LyricData({
    required this.lyrics,
    required this.loading,
    required this.error,
    required this.index,
  });

  final Lyrics? lyrics;
  final bool loading;
  final String? error;
  final int index;

  @override
  bool operator ==(Object other) =>
      other is _LyricData &&
      other.lyrics == lyrics &&
      other.loading == loading &&
      other.error == error &&
      other.index == index;

  @override
  int get hashCode => Object.hash(lyrics, loading, error, index);
}

/// 歌词视图（FR-09）：随播放进度高亮当前行并自动居中滚动，点击行可跳转进度。
class LyricView extends StatefulWidget {
  const LyricView({super.key});

  @override
  State<LyricView> createState() => _LyricViewState();
}

class _LyricViewState extends State<LyricView> {
  static const double _lineHeight = AppConstants.lyricLineHeight;

  final ScrollController _controller = ScrollController();
  int _lastScrolledIndex = -1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scheduleScrollTo(int index) {
    if (index == _lastScrolledIndex) return;
    _lastScrolledIndex = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final target = (index < 0 ? 0 : index) * _lineHeight;
      final max = _controller.position.maxScrollExtent;
      final clamped = target.clamp(0.0, max).toDouble();
      _controller.animateTo(
        clamped,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Selector<PlaybackStateNotifier, _LyricData>(
      selector: (_, s) => _LyricData(
        lyrics: s.lyrics,
        loading: s.lyricsLoading,
        error: s.lyricsError,
        index: s.lyrics?.lineIndexAt(s.position) ?? -1,
      ),
      shouldRebuild: (a, b) => a != b,
      builder: (context, data, _) {
        if (data.loading && data.lyrics == null) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4)),
                SizedBox(height: 12),
                Text('歌词加载中…', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              ],
            ),
          );
        }
        final lyrics = data.lyrics;
        if (lyrics == null || lyrics.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lyrics_outlined, size: 36, color: AppColors.textSecondary),
                  const SizedBox(height: 12),
                  Text(
                    data.error ?? '暂无歌词',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, height: 1.5),
                  ),
                ],
              ),
            ),
          );
        }

        _scheduleScrollTo(data.index);
        final lines = lyrics.lines;
        final coordinator = context.read<PlaybackCoordinator>();
        return LayoutBuilder(
          builder: (context, constraints) {
            final verticalPadding = ((constraints.maxHeight - _lineHeight) / 2).clamp(0.0, double.infinity);
            return ListView.builder(
              controller: _controller,
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.symmetric(vertical: verticalPadding),
              itemExtent: _lineHeight,
              itemCount: lines.length,
              itemBuilder: (context, index) {
                final isCurrent = index == data.index;
                final line = lines[index];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => coordinator.seek(line.time),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 180),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: isCurrent ? 18 : 15,
                          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                          color: isCurrent
                              ? AppColors.primary
                              : AppColors.textSecondary.withValues(alpha: 0.72),
                        ),
                        child: Text(
                          line.text.isEmpty ? '♪' : line.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

typedef _LyricPreviewData = ({bool loading, String? error, String? text});

/// 播放页底部的歌词预览：仅订阅当前歌词行文本，点击进入歌词页。
class LyricPreview extends StatelessWidget {
  const LyricPreview({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Selector<PlaybackStateNotifier, _LyricPreviewData>(
      selector: (_, s) {
        if (s.lyricsLoading) return (loading: true, error: null, text: null);
        if (s.lyricsError != null) return (loading: false, error: s.lyricsError, text: null);
        final lyrics = s.lyrics;
        if (lyrics == null || lyrics.isEmpty) return (loading: false, error: null, text: null);
        final index = lyrics.lineIndexAt(s.position);
        final text = index < 0 ? lyrics.lines.first.text : lyrics.lines[index].text;
        return (loading: false, error: null, text: text.isEmpty ? '♪' : text);
      },
      shouldRebuild: (a, b) => a.loading != b.loading || a.error != b.error || a.text != b.text,
      builder: (context, data, _) {
        final String text;
        var muted = true;
        if (data.loading) {
          text = '歌词加载中…';
        } else if (data.error != null) {
          text = '歌词加载失败：${data.error}';
        } else if (data.text == null) {
          text = '暂无歌词';
        } else {
          text = data.text!;
          muted = false;
        }
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: muted ? AppColors.textSecondary : AppColors.textPrimary.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_up_rounded, size: 18, color: AppColors.textSecondary),
              ],
            ),
          ),
        );
      },
    );
  }
}
