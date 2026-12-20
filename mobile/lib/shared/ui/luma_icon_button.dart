// 轻影自研图标按钮组件，取代 Material IconButton，提供四种克制表面变体。
// 默认采用 36dp 圆角矩形，海报悬浮（floating）与主色强调（accent）默认采用正圆；
// 仅维护悬停、按压与键盘焦点状态，外层触控热区始终不小于 48dp。
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 图标按钮视觉变体：表面按钮、幽灵透明、海报近白悬浮与主色强调。
enum LumaIconButtonVariant { surface, ghost, floating, accent }

/// 轻影图标按钮，默认 36dp 圆角矩形，`floating` / `accent` 或显式传入 `BoxShape.circle` 时为正圆，
/// 视觉尺寸不足 48dp 时自动向外补足触控热区。
///
/// [LumaIconButtonVariant.floating] 始终使用 `LumaColors.brandPaper` 近白圆底配
/// `LumaColors.brandGraphite` 深色图标，保证在浅色与深色海报上皆具高对比度。
class LumaIconButton extends StatefulWidget {
  /// 创建轻影图标按钮。
  const LumaIconButton({
    super.key,
    required this.icon,
    this.tooltip,
    this.onPressed,
    this.variant = LumaIconButtonVariant.surface,
    this.size = LumaLayout.iconButtonSize,
    this.iconSize,
    this.shape,
    this.borderRadius,
    this.selected = false,
    this.playAccent = false,
    this.badgeDot = false,
    this.badgeColor,
    this.iconColor,
    this.backgroundColor,
    this.focusNode,
    this.autofocus = false,
    this.focusBorderWidth = 2,
  });

  /// 居中展示的图标。
  final IconData icon;

  /// 无障碍语义标签与桌面悬停提示。
  final String? tooltip;

  /// 点击或键盘激活回调；为 null 时进入禁用态。
  final VoidCallback? onPressed;

  /// 视觉变体，默认为 [LumaIconButtonVariant.surface]。
  final LumaIconButtonVariant variant;

  /// 视觉边长或直径，默认 36dp；小于 48dp 时自动扩充触控区至 48dp。
  final double size;

  /// 自定义图标字号；为空时按 [size] 分档推导。
  final double? iconSize;

  /// 自定义按钮形状；为空时 `floating` / `accent` 为正圆，其余变体为圆角矩形。
  final BoxShape? shape;

  /// 矩形形状下的自定义圆角半径；为空时按 [size] 自动匹配控件圆角档位。
  final double? borderRadius;

  /// 是否处于选中态；在 `surface` / `ghost` 下以强调色点亮图标。
  final bool selected;

  /// 为 true 且为 `accent` 变体时，采用 `surfaces.playIconOnPrimaryCta` 图标色。
  final bool playAccent;

  /// 是否在右上角展示轻提示点。
  final bool badgeDot;

  /// 提示点颜色；为空时默认采用 `surfaces.accent`。
  final Color? badgeColor;

  /// 自定义图标色，覆盖变体默认色。
  final Color? iconColor;

  /// 自定义背景色，覆盖变体默认底色。
  final Color? backgroundColor;

  /// 外部传入的焦点节点；未传入时由组件内部管理。
  final FocusNode? focusNode;

  /// 是否在挂载时自动获取焦点。
  final bool autofocus;

  /// 键盘焦点环线宽；普通端默认 2dp，TV 端可传 3dp。
  final double focusBorderWidth;

  @override
  State<LumaIconButton> createState() => _LumaIconButtonState();
}

class _LumaIconButtonState extends State<LumaIconButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isEnabled => widget.onPressed != null;

  @override
  void didUpdateWidget(LumaIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEnabled && (_hovered || _pressed)) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _activate() {
    if (_isEnabled) {
      widget.onPressed?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;

    final colors = _resolveColors(surfaces: surfaces, elevation: elevation);
    final tapSize = math.max(widget.size, LumaLayout.minTapTarget);
    final resolvedShape =
        widget.shape ??
        switch (widget.variant) {
          LumaIconButtonVariant.floating ||
          LumaIconButtonVariant.accent => BoxShape.circle,
          LumaIconButtonVariant.surface ||
          LumaIconButtonVariant.ghost => BoxShape.rectangle,
        };
    final isCircle = resolvedShape == BoxShape.circle;
    final resolvedRadius =
        widget.borderRadius ??
        (widget.size >= LumaLayout.buttonHeightLarge
            ? LumaRadii.controlLarge
            : widget.size <= 32
            ? LumaRadii.controlSmall
            : LumaRadii.control);
    final resolvedBorderRadius = isCircle
        ? null
        : BorderRadius.circular(resolvedRadius);
    final resolvedIconSize =
        widget.iconSize ??
        (widget.size <= 32
            ? 16.0
            : widget.size <= 40
            ? 18.0
            : (widget.size * 0.45).roundToDouble().clamp(18.0, 36.0));
    final focusColor =
        colors.background.toARGB32() == surfaces.accent.toARGB32()
        ? surfaces.ink
        : surfaces.accent;

    Widget visual = AnimatedContainer(
      // 形态在正圆与圆角矩形间动态切换时重建容器，避免 BoxDecoration.lerp 混入 circle+borderRadius 触发断言。
      key: ValueKey<BoxShape>(resolvedShape),
      duration: LumaMotion.forContext(context, LumaMotion.fast),
      curve: LumaMotion.standard,
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: resolvedBorderRadius,
        color: colors.background,
        border: colors.border,
        boxShadow: colors.shadows,
      ),
      foregroundDecoration: _focused
          ? BoxDecoration(
              shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: resolvedBorderRadius,
              border: Border.all(
                color: focusColor,
                width: widget.focusBorderWidth,
              ),
            )
          : null,
      child: Center(
        child: Icon(
          widget.icon,
          size: resolvedIconSize,
          color: colors.icon,
        ),
      ),
    );

    if (widget.badgeDot) {
      final dotOffset = isCircle ? math.max(2.0, widget.size * 0.08) : 3.0;
      visual = Stack(
        clipBehavior: Clip.none,
        children: [
          visual,
          Positioned(
            top: dotOffset,
            right: dotOffset,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.badgeColor ?? surfaces.accent,
                  border: Border.all(
                    color: surfaces.canvas,
                    width: 1.5,
                  ),
                ),
                child: const SizedBox(width: 8, height: 8),
              ),
            ),
          ),
        ],
      );
    }

    Widget interactive = Semantics(
      button: true,
      enabled: _isEnabled,
      selected: widget.selected,
      label: widget.tooltip,
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        child: Focus(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          canRequestFocus: _isEnabled,
          skipTraversal: !_isEnabled,
          descendantsAreFocusable: false,
          onFocusChange: (value) {
            if (_focused != value) {
              setState(() => _focused = value);
            }
          },
          child: MouseRegion(
            cursor: _isEnabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (_) {
              if (_isEnabled && !_hovered) {
                setState(() => _hovered = true);
              }
            },
            onExit: (_) {
              if (_hovered) {
                setState(() => _hovered = false);
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: _isEnabled
                  ? (_) {
                      if (!_pressed) setState(() => _pressed = true);
                    }
                  : null,
              onTapUp: _isEnabled
                  ? (_) {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTapCancel: _isEnabled
                  ? () {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTap: _isEnabled ? _activate : null,
              child: SizedBox(
                width: tapSize,
                height: tapSize,
                child: Center(child: visual),
              ),
            ),
          ),
        ),
      ),
    );

    final tooltip = widget.tooltip;
    if (tooltip != null && tooltip.isNotEmpty) {
      interactive = Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: interactive,
      );
    }

    return interactive;
  }

  /// 按变体与状态解析底色、图标色、描边与投影。
  _IconButtonColors _resolveColors({
    required LumaSurfaces surfaces,
    required LumaElevation elevation,
  }) {
    if (!_isEnabled) {
      return _IconButtonColors(
        background: widget.variant == LumaIconButtonVariant.ghost
            ? Colors.transparent
            : surfaces.sunken,
        icon: surfaces.faint,
        border: null,
        shadows: const [],
      );
    }

    return switch (widget.variant) {
      LumaIconButtonVariant.surface => () {
        final hasCustomBg = widget.backgroundColor != null;
        final base =
            widget.backgroundColor ??
            (surfaces.isDark ? surfaces.surface : surfaces.raised);
        final bg = _pressed
            ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.10), base)
            : _hovered
            ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.05), base)
            : base;
        return _IconButtonColors(
          background: bg,
          icon:
              widget.iconColor ??
              (widget.selected ? surfaces.accent : surfaces.ink),
          border: hasCustomBg
              ? null
              : Border.all(
                  color: _hovered && !_pressed
                      ? surfaces.ink.withValues(alpha: 0.16)
                      : surfaces.controlBorder,
                  width: LumaStroke.hairline,
                ),
          shadows: hasCustomBg || _pressed ? const [] : elevation.control,
        );
      }(),
      LumaIconButtonVariant.floating => () {
        final base = widget.backgroundColor ?? LumaColors.brandPaper;
        final bg = _pressed
            ? Color.lerp(base, Colors.black, 0.10)!
            : _hovered
            ? Color.lerp(base, Colors.black, 0.04)!
            : base;
        return _IconButtonColors(
          background: bg,
          icon: widget.iconColor ?? LumaColors.brandGraphite,
          border: null,
          shadows: elevation.float,
        );
      }(),
      LumaIconButtonVariant.ghost => () {
        final base = widget.backgroundColor ?? Colors.transparent;
        final bg = _pressed
            ? Color.alphaBlend(
                surfaces.ink.withValues(alpha: LumaOpacity.pressed),
                base,
              )
            : _hovered
            ? Color.alphaBlend(
                surfaces.ink.withValues(alpha: LumaOpacity.hover),
                base,
              )
            : base;
        return _IconButtonColors(
          background: bg,
          icon:
              widget.iconColor ??
              (widget.selected ? surfaces.accent : surfaces.ink),
          border: null,
          shadows: const [],
        );
      }(),
      LumaIconButtonVariant.accent => () {
        final base = widget.backgroundColor ?? surfaces.primaryCta;
        final bg = _pressed
            ? Color.lerp(base, Colors.black, 0.06)!
            : _hovered
            ? Color.lerp(base, Colors.white, 0.04)!
            : base;
        return _IconButtonColors(
          background: bg,
          icon:
              widget.iconColor ??
              (widget.playAccent
                  ? surfaces.playIconOnPrimaryCta
                  : surfaces.onPrimaryCta),
          border: null,
          shadows: elevation.float,
        );
      }(),
    };
  }
}

class _IconButtonColors {
  const _IconButtonColors({
    required this.background,
    required this.icon,
    required this.border,
    required this.shadows,
  });

  final Color background;
  final Color icon;
  final BoxBorder? border;
  final List<BoxShadow> shadows;
}
