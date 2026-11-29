// 轻影自研行内提示横幅组件，取代 MaterialBanner 与旧版紧凑错误条。
// 协同 LumaSurfaces、LumaElevation、LumaExtras、LumaButton 与 LumaIconButton
// 以圆角行内卡呈现状态反馈，不遮挡正文，在窄屏大字号下自动重排动作区。
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'luma_button.dart';
import 'luma_icon_button.dart';

/// 行内提示横幅的语义色调。
enum LumaBannerTone { info, warning, error, progress }

/// 轻影圆角行内状态横幅，用于局部加载、警告、错误重试或轻提示，绝不遮挡正文。
///
/// 左侧为 36dp 柔和语义图标井（[LumaBannerTone.progress] 展示 18dp 进度环），
/// 中间展示 [title] 与可选 [message]，右侧提供可选动作按钮与关闭按钮。
class LumaBanner extends StatelessWidget {
  /// 创建行内提示横幅。
  const LumaBanner({
    super.key,
    required this.title,
    this.message,
    this.tone = LumaBannerTone.info,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    this.dismissTooltip = '关闭',
    this.margin = EdgeInsets.zero,
    this.focusBorderWidth = 2,
  });

  /// 主标题文案。
  final String title;

  /// 可选补充说明文案。
  final String? message;

  /// 语义色调，决定左侧图标井配色与默认图标。
  final LumaBannerTone tone;

  /// 可选自定义图标；[tone] 为 [LumaBannerTone.progress] 时忽略并显示进度环。
  final IconData? icon;

  /// 右侧操作按钮文案；需同时提供 [onAction] 才会显示。
  final String? actionLabel;

  /// 右侧操作按钮回调。
  final VoidCallback? onAction;

  /// 可选关闭回调；非空时显示右侧关闭按钮。
  final VoidCallback? onDismiss;

  /// 关闭按钮的语义与悬停提示文案。
  final String dismissTooltip;

  /// 外层留白，默认为 [EdgeInsets.zero]。
  final EdgeInsetsGeometry margin;

  /// 内部按钮的键盘焦点环线宽；普通端默认 2dp，TV 端可传 3dp。
  final double focusBorderWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final extras = context.luma;

    final well = _resolveWell(
      surfaces: surfaces,
      scheme: scheme,
      extras: extras,
    );
    final hasAction =
        actionLabel != null && actionLabel!.isNotEmpty && onAction != null;
    final hasDismiss = onDismiss != null;
    final hasMessage = message != null && message!.isNotEmpty;

    final leading = SizedBox(
      width: 36,
      height: 36,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: well.background,
        ),
        child: Center(
          child: tone == LumaBannerTone.progress
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(well.foreground),
                  ),
                )
              : Icon(
                  icon ?? well.defaultIcon,
                  size: LumaIconSize.status,
                  color: well.foreground,
                ),
        ),
      ),
    );

    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(color: surfaces.ink),
        ),
        if (hasMessage) ...[
          const SizedBox(height: LumaSpacing.xxs),
          Text(
            message!,
            style: theme.textTheme.bodySmall?.copyWith(color: surfaces.muted),
          ),
        ],
      ],
    );

    final actionButton = hasAction
        ? LumaButton(
            label: actionLabel!,
            onPressed: onAction,
            variant: tone == LumaBannerTone.error
                ? LumaButtonVariant.destructive
                : LumaButtonVariant.ghost,
            size: LumaButtonSize.small,
            accentText: tone != LumaBannerTone.error,
            focusBorderWidth: focusBorderWidth,
          )
        : null;

    final dismissButton = hasDismiss
        ? LumaIconButton(
            icon: Icons.close_rounded,
            tooltip: dismissTooltip,
            onPressed: onDismiss,
            variant: LumaIconButtonVariant.ghost,
            size: 36,
            iconColor: surfaces.muted,
            focusBorderWidth: focusBorderWidth,
          )
        : null;

    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.surface,
        borderRadius: BorderRadius.circular(LumaRadii.large),
        border: surfaces.isDark
            ? Border.all(
                color: surfaces.raisedBorder,
                width: LumaStroke.hairline,
              )
            : null,
        boxShadow: elevation.card,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final effectiveWidth = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width;
          // 窄屏或高字体缩放下将操作按钮折至文案下方，避免挤压标题或溢出。
          final threshold = hasDismiss ? 360.0 : 300.0;
          final stackAction =
              hasAction && (effectiveWidth / scale.clamp(1.0, 3.0)) < threshold;

          if (stackAction) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                LumaSpacing.md,
                LumaSpacing.sm,
                LumaSpacing.sm,
                LumaSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: leading,
                      ),
                      const SizedBox(width: LumaSpacing.sm),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            top: 2,
                            right: hasDismiss ? 0 : LumaSpacing.xs,
                          ),
                          child: textBlock,
                        ),
                      ),
                      ?dismissButton,
                    ],
                  ),
                  const SizedBox(height: LumaSpacing.xs),
                  Padding(
                    padding: const EdgeInsets.only(left: 48),
                    child: actionButton!,
                  ),
                ],
              ),
            );
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              LumaSpacing.md,
              LumaSpacing.sm,
              hasAction || hasDismiss ? LumaSpacing.xs : LumaSpacing.md,
              LumaSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                leading,
                const SizedBox(width: LumaSpacing.sm),
                Expanded(child: textBlock),
                if (actionButton != null) ...[
                  const SizedBox(width: LumaSpacing.xs),
                  actionButton,
                ],
                ?dismissButton,
              ],
            ),
          );
        },
      ),
    );

    return Semantics(
      container: true,
      liveRegion:
          tone == LumaBannerTone.error || tone == LumaBannerTone.warning,
      child: Padding(padding: margin, child: card),
    );
  }

  _BannerWell _resolveWell({
    required LumaSurfaces surfaces,
    required ColorScheme scheme,
    required LumaExtras extras,
  }) => switch (tone) {
    LumaBannerTone.info => _BannerWell(
      background: surfaces.sunken,
      foreground: surfaces.ink,
      defaultIcon: Icons.info_outline_rounded,
    ),
    LumaBannerTone.warning => _BannerWell(
      background: extras.warning.withValues(alpha: 0.14),
      foreground: extras.warning,
      defaultIcon: Icons.warning_amber_rounded,
    ),
    LumaBannerTone.error => _BannerWell(
      background: scheme.error.withValues(alpha: 0.14),
      foreground: scheme.error,
      defaultIcon: Icons.error_outline_rounded,
    ),
    LumaBannerTone.progress => _BannerWell(
      background: surfaces.accentTint,
      foreground: surfaces.accent,
      defaultIcon: Icons.sync_rounded,
    ),
  };
}

class _BannerWell {
  const _BannerWell({
    required this.background,
    required this.foreground,
    required this.defaultIcon,
  });

  final Color background;
  final Color foreground;
  final IconData defaultIcon;
}
