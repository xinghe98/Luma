// 播放器底部工具栏：桌面端左侧为静音圆钮与暖琥珀细音量滑块，移动端为锁定圆钮；
// 右侧按顺序提供选集、清晰度（语义档位）、字幕、音轨、倍速文字胶囊与旋转/全屏圆钮。
// 轨道选择复用 showSingleChoiceSheet，选集/清晰度/倍速走 LumaSheet 专用面板；
// 打开期间均暂停控制层自动隐藏，关闭后恢复计时。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import '../../../core/theme.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import '../../../shared/widgets/single_choice_sheet.dart';
import '../player_controller.dart';
import '../player_selection_controller.dart';
import '../player_track_labels.dart';
import 'player_control_button.dart';
import 'player_selection_sheet.dart';

/// 桌面端音量滑块的固定宽度。
const double _volumeSliderWidth = 120;

/// 播放器底部操作栏；宽屏单行排布，窄屏通过 Wrap 自动折行避免溢出。
class PlayerBottomToolbar extends StatelessWidget {
  /// 构建平台化底栏；桌面显示音量和全屏，移动端保留锁定与旋转。
  const PlayerBottomToolbar({
    super.key,
    required this.controller,
    required this.onRotate,
    this.selection,
    this.isDesktop = false,
    this.isFullScreen = false,
    this.onToggleFullScreen,
  });

  final PlayerController controller;
  final VoidCallback? onRotate;
  final bool isDesktop;
  final bool isFullScreen;
  final VoidCallback? onToggleFullScreen;

  /// 当前页面的剧集/清晰度状态；未提供时保持基础播放工具栏。
  final PlayerSelectionController? selection;

  @override
  Widget build(BuildContext context) {
    // 保持监听对象身份稳定，避免路由退场重建时对已释放的 PlayerController 重新 addListener。
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final choices = selection;
        if (choices == null) return _buildToolbar(context);
        return ListenableBuilder(
          listenable: choices,
          builder: (context, _) => _buildToolbar(context),
        );
      },
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final extras = context.luma;
    final choices = selection;
    final semanticQuality = formatSemanticResolution(
      controller.item.resolution,
    );
    final qualityLabel = semanticQuality.isNotEmpty ? semanticQuality : '清晰度';
    final subtitleActive =
        controller.selectedSubtitle != null &&
        controller.selectedSubtitle != SubtitleTrack.no();

    final leading = isDesktop
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlayerControlButton(
                icon: controller.muted || controller.volume <= 0
                    ? Icons.volume_off_rounded
                    : controller.volume < 0.5
                    ? Icons.volume_down_rounded
                    : Icons.volume_up_rounded,
                tooltip: controller.muted ? '取消静音' : '静音',
                onPressed: controller.toggleMute,
              ),
              SizedBox(
                width: _volumeSliderWidth,
                height: LumaLayout.minTapTarget,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.5,
                    trackShape: const RoundedRectSliderTrackShape(),
                    activeTrackColor: LumaColors.darkAccent,
                    inactiveTrackColor: extras.onPlayerInk.withValues(
                      alpha: 0.24,
                    ),
                    thumbColor: LumaColors.darkAccent,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5.5,
                      disabledThumbRadius: 4.5,
                      elevation: 0,
                      pressedElevation: 0,
                    ),
                    overlayColor: LumaColors.darkAccent.withValues(alpha: 0.16),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                  ),
                  child: Slider(
                    value: controller.volume,
                    onChanged: controller.setLocalVolume,
                    semanticFormatterCallback: (value) =>
                        '音量 ${(value * 100).round()}%',
                  ),
                ),
              ),
            ],
          )
        : PlayerControlButton(
            icon: Icons.lock_open_rounded,
            tooltip: '锁定控制',
            onPressed: () => controller.setLocked(true),
          );

    final actions = <Widget>[
      if (choices != null) ...[
        if (choices.showEpisodes)
          PlayerPillButton(
            key: const ValueKey('player-episodes-button'),
            label: '选集',
            tooltip: '选集',
            onPressed: () => unawaited(
              _chooseSelection(context, PlayerSelectionKind.episodes),
            ),
          ),
        PlayerPillButton(
          key: const ValueKey('player-quality-button'),
          label: qualityLabel,
          tooltip: '清晰度',
          tabularFigures: true,
          onPressed: () => unawaited(
            _chooseSelection(context, PlayerSelectionKind.qualities),
          ),
        ),
      ],
      if (controller.subtitleTracks.isNotEmpty)
        PlayerPillButton(
          label: '字幕',
          tooltip: '字幕',
          active: subtitleActive,
          onPressed: () => unawaited(_chooseSubtitle(context)),
        ),
      if (controller.audioTracks.length > 1)
        PlayerPillButton(
          label: '音轨',
          tooltip: '音轨',
          onPressed: () => unawaited(_chooseAudio(context)),
        ),
      _PlaybackSpeedPill(controller: controller),
      if (isDesktop)
        PlayerControlButton(
          icon: isFullScreen
              ? Icons.fullscreen_exit_rounded
              : Icons.fullscreen_rounded,
          tooltip: isFullScreen ? '退出全屏' : '进入全屏',
          onPressed: onToggleFullScreen,
        )
      else
        PlayerControlButton(
          icon: Icons.screen_rotation_alt_rounded,
          tooltip: '旋转屏幕',
          onPressed: onRotate,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= LumaLayout.navigationRailBreakpoint) {
          return Row(
            children: [
              leading,
              const Spacer(),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: LumaSpacing.xs),
                actions[i],
              ],
            ],
          );
        }
        // 窄屏按控件实际宽度换行，所有入口直接可见且保留完整触控目标。
        return SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: LumaSpacing.xxs,
            runSpacing: LumaSpacing.xxs,
            children: [leading, ...actions],
          ),
        );
      },
    );
  }

  /// 弹出选集/清晰度面板；成功选择或取消后按播放状态恢复计时。
  Future<void> _chooseSelection(
    BuildContext context,
    PlayerSelectionKind kind,
  ) async {
    controller.pauseAutoHide();
    await showPlayerSelectionSheet(context, controller: selection!, kind: kind);
    if (controller.playing && controller.error == null) {
      controller.scheduleHide();
    } else {
      controller.pauseAutoHide();
    }
  }

  /// 弹出字幕轨选择；关闭后恢复控制层自动隐藏计时。
  Future<void> _chooseSubtitle(BuildContext context) async {
    controller.pauseAutoHide();
    final tracks = controller.subtitleTracks;
    final offTrack = SubtitleTrack.no();
    final selected = await showSingleChoiceSheet<SubtitleTrack>(
      context,
      title: '字幕',
      supportingText: '选择字幕轨道',
      selectedValue: controller.selectedSubtitle,
      choices: [
        BottomSheetChoice<SubtitleTrack>(
          value: offTrack,
          label: '关闭',
          icon: Icons.subtitles_off_rounded,
        ),
        for (var i = 0; i < tracks.length; i++)
          BottomSheetChoice<SubtitleTrack>(
            value: tracks[i],
            label: trackLabel(
              title: tracks[i].title,
              language: tracks[i].language,
              index: i,
              fallbackPrefix: '字幕',
            ),
            icon: Icons.subtitles_rounded,
          ),
      ],
    );
    if (selected != null) controller.selectSubtitleTrack(selected);
    controller.scheduleHide();
  }

  /// 弹出音轨选择；关闭后恢复控制层自动隐藏计时。
  Future<void> _chooseAudio(BuildContext context) async {
    controller.pauseAutoHide();
    final tracks = controller.audioTracks;
    final selected = await showSingleChoiceSheet<AudioTrack>(
      context,
      title: '音轨',
      supportingText: '选择音频轨道',
      selectedValue: controller.selectedAudio,
      choices: [
        for (var i = 0; i < tracks.length; i++)
          BottomSheetChoice<AudioTrack>(
            value: tracks[i],
            label: trackLabel(
              title: tracks[i].title,
              language: tracks[i].language,
              index: i,
              fallbackPrefix: '音轨',
            ),
            icon: Icons.audiotrack_rounded,
          ),
      ],
    );
    if (selected != null) controller.selectAudioTrack(selected);
    controller.scheduleHide();
  }
}

/// 倍速文字胶囊入口：以等宽数字展示当前倍速，点击弹出 LumaSheet 倍速面板。
class _PlaybackSpeedPill extends StatelessWidget {
  const _PlaybackSpeedPill({required this.controller});

  final PlayerController controller;

  /// 弹出倍速网格；选择或取消后按播放状态恢复自动隐藏计时。
  Future<void> _chooseSpeed(BuildContext context) async {
    controller.pauseAutoHide();
    final selected = await showPlayerSpeedSheet(
      context,
      controller: controller,
    );
    if (selected != null) controller.setSpeed(selected);
    if (controller.playing && controller.error == null) {
      controller.scheduleHide();
    } else {
      controller.pauseAutoHide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final speed = controller.speed;
    final speedLabel = speed == speed.roundToDouble()
        ? '${speed.toStringAsFixed(1)}×'
        : '$speed×';
    return PlayerPillButton(
      label: speedLabel,
      tooltip: '播放速度',
      active: (speed - 1.0).abs() >= 0.001,
      tabularFigures: true,
      onPressed: () => unawaited(_chooseSpeed(context)),
    );
  }
}
