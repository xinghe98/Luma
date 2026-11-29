// 轻影通用表面与软底图标井原语，提供无描边圆角容器与统一阴影/亮度阶梯。
// 依赖 LumaSurfaces、LumaElevation 与 LumaFocusableSurface；组件自身无状态。
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../interaction/luma_focusable_surface.dart';

/// 轻影标准圆角表面，统一承载分组、信息卡与浮层容器。
///
/// 浅色主题使用暖墨弥散阴影表达层次，深色主题自动取消阴影，改由表面亮度阶梯
/// 与 [LumaSurfaces.raisedBorder] 区分层级；设置 [onTap] 后自动接入
/// [LumaFocusableSurface] 提供无水波纹的触控、键鼠与焦点反馈。
class LumaSurface extends StatelessWidget {
  /// 创建标准或浮起圆角表面。
  const LumaSurface({
    super.key,
    required this.child,
    this.radius = LumaRadii.card,
    this.borderRadius,
    this.elevation,
    this.raised = false,
    this.color,
    this.padding = const EdgeInsets.all(LumaSpacing.md),
    this.clipBehavior = Clip.antiAlias,
    this.onTap,
    this.onLongPress,
    this.semanticsLabel,
    this.focusBorderWidth = 2,
    this.focusNode,
    this.autofocus = false,
    this.onFocusChange,
    this.focusId,
  });

  /// 表面内部承载的内容。
  final Widget child;

  /// 圆角半径，默认使用 [LumaRadii.card]（20dp）。
  final double radius;

  /// 自定义非均匀圆角；提供时优先于 [radius]。
  final BorderRadius? borderRadius;

  /// 阴影层级；未指定时普通表面为 [LumaElevationLevel.card]，
  /// [raised] 为 true 时自动升级为 [LumaElevationLevel.float]。
  final LumaElevationLevel? elevation;

  /// 是否使用浮起层表面色（[LumaSurfaces.raised]）并在深色下附带微高光边。
  final bool raised;

  /// 自定义填充色；为空时按 [raised] 自动选取 `surface` 或 `raised`。
  final Color? color;

  /// 内部留白，默认四边 16dp。
  final EdgeInsetsGeometry padding;

  /// 子内容裁切策略；默认抗锯齿裁切以保证圆角内子项不溢出。
  final Clip clipBehavior;

  /// 点击或键盘激活回调；非空时表面可交互并满足最小 48dp 触控区。
  final VoidCallback? onTap;

  /// 长按回调，仅在 [onTap] 非空时生效。
  final VoidCallback? onLongPress;

  /// 无障碍语义标签，仅在 [onTap] 非空时透传给可聚焦表面。
  final String? semanticsLabel;

  /// 键盘焦点描边宽度，默认 2dp，TV 端可传入 [LumaTvLayout.focusStroke]。
  final double focusBorderWidth;

  /// 可选外部焦点节点。
  final FocusNode? focusNode;

  /// 是否在挂载时自动请求焦点。
  final bool autofocus;

  /// 焦点变化回调。
  final ValueChanged<bool>? onFocusChange;

  /// TV 焦点集合内的稳定标识。
  final String? focusId;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final resolvedElevation =
        elevation ??
        (raised ? LumaElevationLevel.float : LumaElevationLevel.card);
    final resolvedColor =
        color ?? (raised ? surfaces.raised : surfaces.surface);
    final resolvedRadius = borderRadius ?? BorderRadius.circular(radius);
    final shadows = context.lumaElevation.of(resolvedElevation);
    final showRaisedBorder = raised && surfaces.raisedBorder.a > 0;

    Widget content;
    if (onTap != null) {
      content = ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: LumaLayout.minTapTarget,
          minHeight: LumaLayout.minTapTarget,
        ),
        child: LumaFocusableSurface(
          label: semanticsLabel ?? '',
          onActivate: onTap!,
          onLongPress: onLongPress,
          borderRadius: resolvedRadius,
          contentPadding: padding,
          focusBorderWidth: focusBorderWidth,
          focusNode: focusNode,
          autofocus: autofocus,
          onFocusChange: onFocusChange,
          focusId: focusId,
          child: child,
        ),
      );
    } else {
      content = padding == EdgeInsets.zero
          ? child
          : Padding(padding: padding, child: child);
    }

    if (clipBehavior != Clip.none) {
      content = ClipRRect(
        borderRadius: resolvedRadius,
        clipBehavior: clipBehavior,
        child: content,
      );
    }

    if (showRaisedBorder) {
      content = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: resolvedRadius,
          border: Border.all(
            color: surfaces.raisedBorder,
            width: LumaStroke.hairline,
          ),
        ),
        child: content,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: resolvedColor,
        borderRadius: resolvedRadius,
        boxShadow: shadows,
      ),
      child: content,
    );
  }
}

/// 软底图标井，用于在列表行、概览条与状态卡片中柔化图标视觉重量。
///
/// 配色优先级为：显式 [color]（自动叠加 14% 浅底）> [accent]（琥珀浅底配强调色）
/// > 默认中性（`sunken` 底配 `muted` 图标）。
class LumaIconWell extends StatelessWidget {
  /// 创建软底图标井，默认渲染为 38dp 正圆、内含 20dp 图标。
  const LumaIconWell({
    super.key,
    required this.icon,
    this.size = 38,
    this.iconSize = LumaIconSize.compact,
    this.accent = false,
    this.color,
    this.backgroundColor,
    this.borderRadius,
    this.semanticLabel,
  });

  /// 图标数据。
  final IconData icon;

  /// 容器宽高，默认 38dp。
  final double size;

  /// 图标尺寸，默认 20dp。
  final double iconSize;

  /// 是否使用主题琥珀强调色方案。
  final bool accent;

  /// 自定义图标主色；提供时底色自动采用其 14% 透明度浅底。
  final Color? color;

  /// 显式覆盖底色；为空时按配色规则自动推导。
  final Color? backgroundColor;

  /// 非空时渲染为圆角矩形，为空时渲染为正圆。
  final BorderRadius? borderRadius;

  /// 图标无障碍语义标签。
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final Color resolvedForeground;
    final Color resolvedBackground;

    if (color != null) {
      resolvedForeground = color!;
      resolvedBackground = backgroundColor ?? color!.withValues(alpha: 0.14);
    } else if (accent) {
      resolvedForeground = surfaces.isDark
          ? surfaces.accent
          : surfaces.accentText;
      resolvedBackground = backgroundColor ?? surfaces.accentTint;
    } else {
      resolvedForeground = surfaces.muted;
      resolvedBackground = backgroundColor ?? surfaces.sunken;
    }

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: resolvedBackground,
          shape: borderRadius == null ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: borderRadius,
        ),
        child: Center(
          child: Icon(
            icon,
            size: iconSize,
            color: resolvedForeground,
            semanticLabel: semanticLabel,
          ),
        ),
      ),
    );
  }
}
