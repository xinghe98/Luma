// 轻影自研胶囊按钮组件，取代 Material 默认按钮，统一四档视觉变体与三档尺寸。
// 协同 LumaSurfaces、LumaElevation、LumaMotion 与 AdaptiveActionWidth 渲染状态，
// 仅维护悬停、按压与键盘焦点外观，不持有业务状态。
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../layout/adaptive_action_width.dart';

/// 按钮视觉层级：主操作、次操作、幽灵文字与破坏性操作。
enum LumaButtonVariant { primary, secondary, ghost, destructive }

/// 按钮视觉高度档位：小 36dp、中 44dp、大 52dp，外层触控区均补足至至少 48dp。
enum LumaButtonSize { small, medium, large }

/// 轻影基础胶囊按钮，支持鼠标悬停、按压反馈、键盘焦点环与 Enter/Space 激活。
///
/// 禁用态使用 `surfaces.sunken` 底色配 `surfaces.faint` 文字，加载态禁止点击并以
/// 16dp 柔和进度环替代前置图标。
class LumaButton extends StatefulWidget {
  /// 创建轻影胶囊按钮。
  ///
  /// 当 [playAccent] 为 true 且 [variant] 为 [LumaButtonVariant.primary] 时，
  /// 前置图标采用 `surfaces.playIconOnPrimaryCta`（浅色暖石墨主钮配暖琥珀三角，
  /// 深色暖琥珀主钮配深墨三角）。
  const LumaButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = LumaButtonVariant.primary,
    this.size = LumaButtonSize.medium,
    this.playAccent = false,
    this.accentText = false,
    this.loading = false,
    this.expand = false,
    this.adaptiveWidth = false,
    this.adaptiveMaxWidth = LumaLayout.actionMaxWidth,
    this.adaptiveAlignment = Alignment.center,
    this.focusNode,
    this.autofocus = false,
    this.focusBorderWidth = 2,
  });

  /// 按钮文案。
  final String label;

  /// 点击或键盘激活回调；为 null 且未加载时进入禁用态。
  final VoidCallback? onPressed;

  /// 可选前置图标；[loading] 为 true 时由 16dp 进度环替代。
  final IconData? icon;

  /// 视觉变体，默认为 [LumaButtonVariant.primary]。
  final LumaButtonVariant variant;

  /// 视觉高度档位，默认为 [LumaButtonSize.medium]。
  final LumaButtonSize size;

  /// 为 true 且为主按钮时，以品牌播放强调色渲染前置图标。
  final bool playAccent;

  /// 为 true 且为幽灵按钮时，文字与图标使用 `surfaces.accentText`。
  final bool accentText;

  /// 是否处于加载态；为 true 时阻止交互并展示 16dp 柔和转圈。
  final bool loading;

  /// 是否横向占满可用宽度。
  final bool expand;

  /// 是否以 [AdaptiveActionWidth] 控制宽屏最大宽度。
  final bool adaptiveWidth;

  /// [adaptiveWidth] 开启时的宽屏最大宽度上限。
  final double adaptiveMaxWidth;

  /// [adaptiveWidth] 开启时的水平对齐方式。
  final AlignmentGeometry adaptiveAlignment;

  /// 外部传入的焦点节点；未传入时由组件内部管理。
  final FocusNode? focusNode;

  /// 是否在挂载时自动获取焦点。
  final bool autofocus;

  /// 键盘焦点环线宽；普通端默认 2dp，TV 端可传 3dp。
  final double focusBorderWidth;

  @override
  State<LumaButton> createState() => _LumaButtonState();
}

class _LumaButtonState extends State<LumaButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isInteractive => widget.onPressed != null && !widget.loading;
  bool get _isDisabled => widget.onPressed == null && !widget.loading;

  @override
  void didUpdateWidget(LumaButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isInteractive && (_hovered || _pressed)) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _activate() {
    if (_isInteractive) {
      widget.onPressed?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;

    final metrics = _ButtonMetrics.fromSize(widget.size);
    final colors = _resolveColors(
      surfaces: surfaces,
      scheme: scheme,
      elevation: elevation,
    );
    final pillRadius = BorderRadius.circular(LumaRadii.pill);
    final effectiveExpand = widget.expand || widget.adaptiveWidth;
    final verticalTapInset = metrics.height < LumaLayout.minTapTarget
        ? (LumaLayout.minTapTarget - metrics.height) / 2
        : 0.0;

    final baseStyle = switch (widget.size) {
      LumaButtonSize.small => theme.textTheme.labelMedium,
      LumaButtonSize.medium => theme.textTheme.labelLarge,
      LumaButtonSize.large => theme.textTheme.titleSmall,
    };
    final textStyle = (baseStyle ?? const TextStyle(fontSize: 14)).copyWith(
      color: colors.foreground,
      fontWeight: widget.variant == LumaButtonVariant.ghost
          ? FontWeight.w500
          : FontWeight.w600,
    );

    final focusColor =
        colors.background.toARGB32() == surfaces.accent.toARGB32()
        ? surfaces.ink
        : surfaces.accent;

    Widget visual = AnimatedContainer(
      duration: LumaMotion.forContext(context, LumaMotion.fast),
      curve: LumaMotion.standard,
      constraints: BoxConstraints(
        minWidth: effectiveExpand ? 0 : LumaLayout.minTapTarget,
        minHeight: metrics.height,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: metrics.horizontalPadding,
        vertical: metrics.verticalPadding,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: pillRadius,
        border: colors.border,
        boxShadow: colors.shadows,
      ),
      foregroundDecoration: _focused
          ? BoxDecoration(
              borderRadius: pillRadius,
              border: Border.all(
                color: focusColor,
                width: widget.focusBorderWidth,
              ),
            )
          : null,
      child: Row(
        mainAxisSize: effectiveExpand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.loading) ...[
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(colors.icon),
              ),
            ),
            const SizedBox(width: LumaSpacing.xs),
          ] else if (widget.icon != null) ...[
            Icon(widget.icon, size: metrics.iconSize, color: colors.icon),
            const SizedBox(width: LumaSpacing.xs),
          ],
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: textStyle,
            ),
          ),
        ],
      ),
    );

    if (effectiveExpand) {
      visual = SizedBox(width: double.infinity, child: visual);
    }

    Widget button = Semantics(
      button: true,
      enabled: _isInteractive,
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
          canRequestFocus: _isInteractive,
          skipTraversal: !_isInteractive,
          descendantsAreFocusable: false,
          onFocusChange: (value) {
            if (_focused != value) {
              setState(() => _focused = value);
            }
          },
          child: MouseRegion(
            cursor: _isInteractive
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (_) {
              if (_isInteractive && !_hovered) {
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
              onTapDown: _isInteractive
                  ? (_) {
                      if (!_pressed) setState(() => _pressed = true);
                    }
                  : null,
              onTapUp: _isInteractive
                  ? (_) {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTapCancel: _isInteractive
                  ? () {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTap: _isInteractive ? _activate : null,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: verticalTapInset),
                child: visual,
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.adaptiveWidth) {
      button = AdaptiveActionWidth(
        maxWidth: widget.adaptiveMaxWidth,
        alignment: widget.adaptiveAlignment,
        child: button,
      );
    }

    return button;
  }

  /// 按变体与当前交互态计算背景、文字、图标、描边与阴影。
  _ButtonColors _resolveColors({
    required LumaSurfaces surfaces,
    required ColorScheme scheme,
    required LumaElevation elevation,
  }) {
    if (_isDisabled) {
      return _ButtonColors(
        background: widget.variant == LumaButtonVariant.ghost
            ? Colors.transparent
            : surfaces.sunken,
        foreground: surfaces.faint,
        icon: surfaces.faint,
        border: null,
        shadows: const [],
      );
    }

    return switch (widget.variant) {
      LumaButtonVariant.primary => () {
        final base = surfaces.primaryCta;
        final bg = _pressed
            ? Color.lerp(base, Colors.black, 0.06)!
            : _hovered
            ? Color.lerp(base, Colors.white, 0.04)!
            : base;
        return _ButtonColors(
          background: bg,
          foreground: surfaces.onPrimaryCta,
          icon: widget.playAccent
              ? surfaces.playIconOnPrimaryCta
              : surfaces.onPrimaryCta,
          border: null,
          shadows: const [],
        );
      }(),
      LumaButtonVariant.secondary => () {
        final base = surfaces.surface;
        final bg = _pressed
            ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.08), base)
            : _hovered
            ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.04), base)
            : base;
        return _ButtonColors(
          background: bg,
          foreground: surfaces.ink,
          icon: surfaces.ink,
          border: surfaces.isDark
              ? Border.all(
                  color: surfaces.raisedBorder,
                  width: LumaStroke.hairline,
                )
              : null,
          shadows: elevation.card,
        );
      }(),
      LumaButtonVariant.ghost => () {
        final fg = widget.accentText ? surfaces.accentText : surfaces.muted;
        final bg = _pressed
            ? surfaces.ink.withValues(alpha: LumaOpacity.pressed)
            : _hovered
            ? surfaces.ink.withValues(alpha: LumaOpacity.hover)
            : Colors.transparent;
        return _ButtonColors(
          background: bg,
          foreground: fg,
          icon: fg,
          border: null,
          shadows: const [],
        );
      }(),
      LumaButtonVariant.destructive => () {
        final bg = _pressed
            ? scheme.error.withValues(alpha: 0.24)
            : _hovered
            ? scheme.error.withValues(alpha: 0.18)
            : scheme.error.withValues(alpha: 0.12);
        return _ButtonColors(
          background: bg,
          foreground: scheme.error,
          icon: scheme.error,
          border: null,
          shadows: const [],
        );
      }(),
    };
  }
}

class _ButtonMetrics {
  const _ButtonMetrics({
    required this.height,
    required this.horizontalPadding,
    required this.verticalPadding,
    required this.iconSize,
  });

  final double height;
  final double horizontalPadding;
  final double verticalPadding;
  final double iconSize;

  factory _ButtonMetrics.fromSize(LumaButtonSize size) => switch (size) {
    LumaButtonSize.small => const _ButtonMetrics(
      height: LumaLayout.buttonHeightSmall,
      horizontalPadding: 14,
      verticalPadding: 4,
      iconSize: 16,
    ),
    LumaButtonSize.medium => const _ButtonMetrics(
      height: LumaLayout.buttonHeight,
      horizontalPadding: 20,
      verticalPadding: 6,
      iconSize: 18,
    ),
    LumaButtonSize.large => const _ButtonMetrics(
      height: LumaLayout.buttonHeightLarge,
      horizontalPadding: 24,
      verticalPadding: 8,
      iconSize: 20,
    ),
  };
}

class _ButtonColors {
  const _ButtonColors({
    required this.background,
    required this.foreground,
    required this.icon,
    required this.border,
    required this.shadows,
  });

  final Color background;
  final Color foreground;
  final Color icon;
  final BoxBorder? border;
  final List<BoxShadow> shadows;
}
