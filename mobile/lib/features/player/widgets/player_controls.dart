// 播放器全屏控制层组合：负责编排顶栏、中央运输区（或播完覆盖层）、时间轴与底部工具栏；
// 锁屏态仅在左侧居中保留一枚 44dp 圆形暗透解锁钮（48dp 热区），避免大面积遮挡画面。
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../player_controller.dart';
import '../player_selection_controller.dart';
import 'player_bottom_toolbar.dart';
import 'player_center_controls.dart';
import 'player_control_button.dart';
import 'player_ended_overlay.dart';
import 'player_timeline.dart';
import 'player_top_bar.dart';

/// 普通端（手机/平板/桌面）全屏播放控制层；TV 端独立使用 TvPlayerControls。
class PlayerControls extends StatelessWidget {
  /// 显示全屏控制；桌面端改用音量和窗口全屏，移动端保留锁定与旋转。
  const PlayerControls({
    super.key,
    required this.controller,
    required this.onBack,
    this.onMinimize,
    required this.onRotate,
    this.selection,
    this.isDesktop = false,
    this.isFullScreen = false,
    this.onToggleFullScreen,
  });

  final PlayerController controller;
  final VoidCallback onBack;
  final VoidCallback? onMinimize;
  final VoidCallback? onRotate;
  final bool isDesktop;
  final bool isFullScreen;
  final VoidCallback? onToggleFullScreen;

  /// 剧集/清晰度选择控制器，透传给底部工具栏与播完覆盖层。
  final PlayerSelectionController? selection;

  /// 若当前剧集存在下一集则返回其条目，供播完覆盖层提供连播入口。
  PlayerMediaChoice? _nextEpisode() {
    final choices = selection;
    if (choices == null || !choices.showEpisodes) return null;
    final currentId = choices.selectedEpisodeMediaId;
    if (currentId == null) return null;
    final episodes = choices.episodes;
    final index = episodes.indexWhere((item) => item.mediaId == currentId);
    if (index < 0 || index + 1 >= episodes.length) return null;
    return episodes[index + 1];
  }

  @override
  Widget build(BuildContext context) {
    if (controller.locked) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.all(LumaSpacing.md),
          child: PlayerControlButton(
            key: const ValueKey('player-unlock-button'),
            icon: Icons.lock_rounded,
            tooltip: '已锁定，点击解锁',
            onPressed: () => controller.setLocked(false),
          ),
        ),
      );
    }
    final nextEpisode = controller.completed ? _nextEpisode() : null;
    return Column(
      children: [
        PlayerTopBar(
          title: controller.item.title,
          resolution: controller.item.resolution,
          onBack: onBack,
          onMinimize: onMinimize,
        ),
        const Spacer(),
        // 播完时用结束态替换中央控制；返回与重播由页面级回调处理。
        controller.completed
            ? PlayerEndedOverlay(
                controller: controller,
                onNextEpisode: nextEpisode == null
                    ? null
                    : () => unawaited(
                        selection!.selectEpisode(nextEpisode.mediaId),
                      ),
                onExit: () => unawaited(Navigator.of(context).maybePop()),
              )
            : PlayerCenterControls(controller: controller),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LumaSpacing.lg,
            0,
            LumaSpacing.lg,
            LumaSpacing.md,
          ),
          child: Column(
            children: [
              PlayerTimeline(controller: controller),
              PlayerBottomToolbar(
                controller: controller,
                onRotate: onRotate,
                selection: selection,
                isDesktop: isDesktop,
                isFullScreen: isFullScreen,
                onToggleFullScreen: onToggleFullScreen,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
