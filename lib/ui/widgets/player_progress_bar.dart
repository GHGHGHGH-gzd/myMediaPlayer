import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../services/audio/playback_coordinator.dart';
import '../../state/playback_state_notifier.dart';

typedef _ProgressData = ({Duration position, Duration duration});

/// 播放进度条（FR-07）：拖动期间使用本地拖拽值，松手后统一 seek；
/// 仅订阅进度与时长，其它状态变化不触发重建。
class PlayerProgressBar extends StatefulWidget {
  const PlayerProgressBar({super.key, this.sliderHeight = 40});

  final double sliderHeight;

  @override
  State<PlayerProgressBar> createState() => _PlayerProgressBarState();
}

class _PlayerProgressBarState extends State<PlayerProgressBar> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    const timeStyle = TextStyle(
      fontSize: 11,
      color: AppColors.textSecondary,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    return Selector<PlaybackStateNotifier, _ProgressData>(
      selector: (_, s) => (position: s.position, duration: s.duration),
      shouldRebuild: (a, b) => a.position != b.position || a.duration != b.duration,
      builder: (context, data, _) {
        final maxMs = data.duration.inMilliseconds.toDouble();
        final hasDuration = maxMs > 0;
        final rawMs = _dragMs ?? data.position.inMilliseconds.toDouble();
        final valueMs = hasDuration ? rawMs.clamp(0.0, maxMs).toDouble() : 0.0;
        final shown = Duration(milliseconds: rawMs.round());
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: widget.sliderHeight,
              child: Slider(
                min: 0,
                max: hasDuration ? maxMs : 1,
                value: hasDuration ? valueMs : 0,
                onChangeStart: hasDuration ? (v) => setState(() => _dragMs = v) : null,
                onChanged: hasDuration ? (v) => setState(() => _dragMs = v) : null,
                onChangeEnd: hasDuration
                    ? (v) {
                        setState(() => _dragMs = null);
                        context.read<PlaybackCoordinator>().seek(Duration(milliseconds: v.round()));
                      }
                    : null,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Text(formatDuration(shown), style: timeStyle),
                  const Spacer(),
                  Text(formatDuration(data.duration), style: timeStyle),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
