// 播放结束态覆盖层：居中展示暗透图标徽章、「已播放完毕」与重播、下一集（可选）、
// 返回操作按钮。内部固定使用深色观影主题下的 LumaButton，避免浅色主题出现白底浮块。
// 纯展示组件，不持有状态，重播、连播与退出通过回调交还调用方。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';
import '../player_controller.dart';

/// 播放到结尾后的操作层；[onExit] 负责返回上一页，[onNextEpisode] 可选提供连播入口。
class PlayerEndedOverlay extends StatelessWidget {
  /// 构建结束态覆盖层；[television] 为 true 时主操作按钮自动获焦并使用 TV 焦点线宽。
  const PlayerEndedOverlay({
    super.key,
    required this.controller,
    required this.onExit,
    this.television = false,
    this.onNextEpisode,
  });

  final PlayerController controller;
  final VoidCallback onExit;
  final bool television;

  /// 可选下一集回调；存在时展示「下一集」为主按钮，其余动作降为次级按钮。
  final VoidCallback? onNextEpisode;

  @override
  Widget build(BuildContext context) {
    final extras = context.luma;
    final textTheme = Theme.of(context).textTheme;
    final buttonSize = television
        ? LumaButtonSize.large
        : LumaButtonSize.medium;
    final focusWidth = television ? LumaTvLayout.focusStroke : 2.0;
    final hasNext = onNextEpisode != null;

    Widget wrapTv(Widget child) {
      if (!television) return child;
      return ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: LumaTvLayout.controlMinHeight,
        ),
        child: child,
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.alphaBlend(
                  extras.onPlayerInk.withValues(alpha: 0.12),
                  extras.playerInk.withValues(alpha: 0.56),
                ),
                border: Border.all(
                  color: extras.onPlayerInk.withValues(alpha: 0.22),
                  width: LumaStroke.hairline,
                ),
              ),
              child: SizedBox(
                width: 52,
                height: 52,
                child: Icon(
                  Icons.replay_rounded,
                  size: LumaIconSize.prominent,
                  color: extras.onPlayerInk,
                ),
              ),
            ),
            const SizedBox(height: LumaSpacing.xs),
            Text(
              '已播放完毕',
              style: textTheme.titleLarge?.copyWith(color: extras.onPlayerInk),
            ),
            const SizedBox(height: LumaSpacing.md),
            // 播放器结束层始终叠在暗色视频上，按钮固定采用深色观影主题令牌保证对比度。
            Theme(
              data: LumaTheme.dark(),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: LumaSpacing.sm,
                runSpacing: LumaSpacing.xs,
                children: [
                  if (hasNext)
                    wrapTv(
                      LumaButton(
                        label: '下一集',
                        icon: Icons.skip_next_rounded,
                        variant: LumaButtonVariant.primary,
                        size: buttonSize,
                        autofocus: television,
                        focusBorderWidth: focusWidth,
                        onPressed: onNextEpisode,
                      ),
                    ),
                  wrapTv(
                    LumaButton(
                      label: '重播',
                      icon: Icons.replay_rounded,
                      variant: hasNext
                          ? LumaButtonVariant.secondary
                          : LumaButtonVariant.primary,
                      size: buttonSize,
                      autofocus: television && !hasNext,
                      focusBorderWidth: focusWidth,
                      onPressed: controller.replay,
                    ),
                  ),
                  wrapTv(
                    LumaButton(
                      label: '返回',
                      variant: LumaButtonVariant.secondary,
                      size: buttonSize,
                      focusBorderWidth: focusWidth,
                      onPressed: onExit,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
