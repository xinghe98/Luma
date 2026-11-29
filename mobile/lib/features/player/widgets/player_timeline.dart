// 播放器进度时间轴：等宽数字显示当前与总时长，轨道采用暖琥珀主进度条叠加
// 柔和已缓冲进度与轻量圆形滑块，保留拖动预览、提交定位与无障碍读数。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/formatters/duration_formatter.dart';
import '../player_controller.dart';

/// 播放进度时间轴；兼容普通全屏控制层与 TV 进度预览条。
class PlayerTimeline extends StatelessWidget {
  /// 构建进度时间轴；拖动期间通过 [PlayerController] 同步预览与提交定位。
  const PlayerTimeline({super.key, required this.controller});

  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    final onInk = context.luma.onPlayerInk;
    // 播放器处于恒定深色放映环境，进行中进度始终使用晨光琥珀强调色。
    const timelineColor = LumaColors.darkAccent;
    final durationMs = controller.duration.inMilliseconds.toDouble();
    final positionMs = controller.position.inMilliseconds.clamp(
      0,
      controller.duration.inMilliseconds,
    );
    final bufferedMs = controller.buffered.inMilliseconds.clamp(
      0,
      controller.duration.inMilliseconds,
    );
    final timeStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: onInk,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Row(
      children: [
        Text(formatClock(controller.position), style: timeStyle),
        const SizedBox(width: LumaSpacing.xs),
        Expanded(
          child: SizedBox(
            height: LumaLayout.minTapTarget,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                trackShape: const RoundedRectSliderTrackShape(),
                activeTrackColor: timelineColor,
                secondaryActiveTrackColor: onInk.withValues(alpha: 0.36),
                inactiveTrackColor: onInk.withValues(alpha: 0.22),
                thumbColor: timelineColor,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 6.5,
                  disabledThumbRadius: 5,
                  elevation: 0,
                  pressedElevation: 0,
                ),
                overlayColor: timelineColor.withValues(alpha: 0.16),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: durationMs <= 0 ? 0 : positionMs.toDouble(),
                secondaryTrackValue: durationMs <= 0 || bufferedMs <= 0
                    ? null
                    : bufferedMs.toDouble(),
                max: durationMs <= 0 ? 1 : durationMs,
                semanticFormatterCallback: durationMs <= 0
                    ? null
                    : (value) =>
                          '${formatClock(Duration(milliseconds: value.round()))}'
                          ' / ${formatClock(controller.duration)}',
                onChangeStart: (_) => controller.beginScrub(),
                onChanged: (value) => controller.updateScrub(
                  Duration(milliseconds: value.round()),
                ),
                onChangeEnd: (_) => controller.commitScrub(),
              ),
            ),
          ),
        ),
        const SizedBox(width: LumaSpacing.xs),
        Text(formatClock(controller.duration), style: timeStyle),
      ],
    );
  }
}
