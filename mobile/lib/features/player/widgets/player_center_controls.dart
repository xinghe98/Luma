// 播放器中央核心运输区：72dp 居中播放/暂停圆钮与左右 56dp 快退/快进 10 秒圆钮
// 组成主次清晰的视觉层级，并在极窄竖屏（< 360dp）下等比微缩避免横向溢出。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../player_controller.dart';
import 'player_control_button.dart';

/// 播放器中央播放/暂停与 ±10 秒控制组；直接调用 [PlayerController] 控制播放。
class PlayerCenterControls extends StatelessWidget {
  /// 构建中央运输控制组。
  const PlayerCenterControls({super.key, required this.controller});

  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        final sideDiameter = compact ? 50.0 : 56.0;
        final centerDiameter = compact ? 64.0 : 72.0;
        final sideIconSize = compact ? 26.0 : 28.0;
        final centerIconSize = compact ? 36.0 : 40.0;
        final spacing = compact ? LumaSpacing.lg : LumaSpacing.xl;

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PlayerControlButton(
              icon: Icons.replay_10_rounded,
              tooltip: '快退 10 秒',
              diameter: sideDiameter,
              iconSize: sideIconSize,
              onPressed: () => controller.seekBy(-10),
            ),
            SizedBox(width: spacing),
            PlayerControlButton(
              icon: controller.playing
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              tooltip: controller.playing ? '暂停' : '播放',
              diameter: centerDiameter,
              iconSize: centerIconSize,
              prominent: true,
              onPressed: controller.togglePlay,
            ),
            SizedBox(width: spacing),
            PlayerControlButton(
              icon: Icons.forward_10_rounded,
              tooltip: '快进 10 秒',
              diameter: sideDiameter,
              iconSize: sideIconSize,
              onPressed: () => controller.seekBy(10),
            ),
          ],
        );
      },
    );
  }
}
