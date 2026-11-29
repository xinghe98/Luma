// 播放器顶栏：自带柔和顶部暗渐隐底幕，左侧为圆形暗透返回钮，中间展示单行片名
// 与语义清晰度胶囊徽标（4K/1080p/720p），右侧按需提供收起到小窗按钮。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import 'player_control_button.dart';

/// 播放器全屏控制层的顶部栏；不持有播放状态，返回与小窗动作通过回调交由页面处理。
class PlayerTopBar extends StatelessWidget {
  /// 显示片名、语义分辨率徽标与返回操作，可选显示收起到应用内小窗的按钮。
  const PlayerTopBar({
    super.key,
    required this.title,
    required this.resolution,
    required this.onBack,
    this.onMinimize,
  });

  final String title;
  final String resolution;
  final VoidCallback onBack;
  final VoidCallback? onMinimize;

  @override
  Widget build(BuildContext context) {
    final extras = context.luma;
    final onInk = extras.onPlayerInk;
    final ink = extras.playerInk;
    final semanticResolution = formatSemanticResolution(resolution);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            ink.withValues(alpha: 0.52),
            ink.withValues(alpha: 0.20),
            ink.withValues(alpha: 0),
          ],
          stops: const [0, 0.65, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LumaSpacing.sm,
          LumaSpacing.xs,
          LumaSpacing.sm,
          LumaSpacing.sm,
        ),
        child: Row(
          children: [
            PlayerControlButton(
              icon: Icons.arrow_back_rounded,
              tooltip: '返回',
              onPressed: onBack,
            ),
            const SizedBox(width: LumaSpacing.xs),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: onInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (semanticResolution.isNotEmpty) ...[
                    const SizedBox(width: LumaSpacing.xs),
                    DecoratedBox(
                      key: const ValueKey('player-resolution-badge'),
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          onInk.withValues(alpha: 0.12),
                          ink.withValues(alpha: 0.46),
                        ),
                        borderRadius: BorderRadius.circular(LumaRadii.pill),
                        border: Border.all(
                          color: onInk.withValues(alpha: 0.16),
                          width: LumaStroke.hairline,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: LumaSpacing.xs,
                          vertical: 2,
                        ),
                        child: Text(
                          semanticResolution,
                          maxLines: 1,
                          softWrap: false,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: onInk.withValues(alpha: 0.92),
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (onMinimize != null) ...[
              const SizedBox(width: LumaSpacing.xs),
              PlayerControlButton(
                icon: Icons.picture_in_picture_alt_rounded,
                tooltip: '小窗播放',
                onPressed: onMinimize,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
