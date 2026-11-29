// 播放器深色观影控制原语：提供圆形暗透控制钮 PlayerControlButton 与文字胶囊
// PlayerPillButton，统一悬停、按压、暖琥珀键盘焦点环与 >= 48dp 触控热区，
// 替代裸 Material IconButton / InkWell，始终工作在 playerInk 深色放映环境中。
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme.dart';

/// 播放器圆形暗透控制按钮。
///
/// 默认渲染 44dp 圆形视觉表面（[prominent] 为 true 时默认 72dp 居中主控圆），
/// 也可通过 [diameter] 自定义视觉直径（如 56dp 快退/快进钮）；
/// 外层触控与点击热区始终不小于 48dp，并保留 [Tooltip] 与无障碍语义。
class PlayerControlButton extends StatefulWidget {
  /// 构建播放器圆形控制按钮；[onPressed] 为 null 时按禁用态展示。
  const PlayerControlButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.prominent = false,
    this.diameter,
    this.iconSize,
    this.focusNode,
    this.autofocus = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// 是否使用中央主控播放/暂停的明亮暗透大圆样式。
  final bool prominent;

  /// 自定义视觉圆直径；未指定时普通款为 44dp，[prominent] 款为 72dp。
  final double? diameter;

  /// 图标尺寸；未指定时按视觉直径自动推导。
  final double? iconSize;

  /// 外部焦点节点；未传入时由组件内部管理。
  final FocusNode? focusNode;

  /// 是否在挂载时自动获取键盘焦点。
  final bool autofocus;

  @override
  State<PlayerControlButton> createState() => _PlayerControlButtonState();
}

class _PlayerControlButtonState extends State<PlayerControlButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isEnabled => widget.onPressed != null;

  @override
  void didUpdateWidget(PlayerControlButton oldWidget) {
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
    final extras = context.luma;
    final visualDiameter =
        widget.diameter ??
        (widget.prominent ? 72.0 : LumaLayout.iconButtonSize);
    final tapSize = math.max(visualDiameter, LumaLayout.minTapTarget);
    final resolvedIconSize =
        widget.iconSize ??
        (widget.prominent
            ? 38.0
            : visualDiameter >= 54
            ? 28.0
            : LumaIconSize.inline);

    final fillColor = _resolveFillColor(extras);
    final rimAlpha = !_isEnabled
        ? 0.06
        : widget.prominent
        ? (_hovered ? 0.36 : 0.26)
        : (_hovered ? 0.24 : 0.14);
    final iconColor = _isEnabled
        ? extras.onPlayerInk
        : extras.onPlayerInk.withValues(alpha: LumaOpacity.disabled);

    final circle = AnimatedContainer(
      duration: LumaMotion.forContext(context, LumaMotion.fast),
      curve: LumaMotion.standard,
      width: visualDiameter,
      height: visualDiameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fillColor,
        border: Border.all(
          color: extras.onPlayerInk.withValues(alpha: rimAlpha),
          width: widget.prominent ? 1.25 : LumaStroke.hairline,
        ),
      ),
      foregroundDecoration: _focused
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: LumaColors.darkAccent, width: 2),
            )
          : null,
      child: Center(
        child: Icon(widget.icon, size: resolvedIconSize, color: iconColor),
      ),
    );

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: _isEnabled,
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
              if (_focused != value) setState(() => _focused = value);
            },
            child: MouseRegion(
              cursor: _isEnabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onEnter: (_) {
                if (_isEnabled && !_hovered) setState(() => _hovered = true);
              },
              onExit: (_) {
                if (_hovered) setState(() => _hovered = false);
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
                  child: Center(child: circle),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 计算暗透圆形底色：在 playerInk 遮底上叠加克制的 onPlayerInk 交互微亮层。
  Color _resolveFillColor(LumaExtras extras) {
    if (!_isEnabled) {
      return extras.playerInk.withValues(alpha: 0.28);
    }
    if (widget.prominent) {
      final highlightAlpha = _pressed
          ? 0.28
          : _hovered
          ? 0.22
          : 0.14;
      final baseAlpha = _pressed ? 0.66 : 0.56;
      return Color.alphaBlend(
        extras.onPlayerInk.withValues(alpha: highlightAlpha),
        extras.playerInk.withValues(alpha: baseAlpha),
      );
    }
    if (_pressed) {
      return Color.alphaBlend(
        extras.onPlayerInk.withValues(alpha: 0.20),
        extras.playerInk.withValues(alpha: 0.58),
      );
    }
    if (_hovered) {
      return Color.alphaBlend(
        extras.onPlayerInk.withValues(alpha: 0.12),
        extras.playerInk.withValues(alpha: 0.52),
      );
    }
    return extras.playerInk.withValues(alpha: 0.46);
  }
}

/// 播放器底部工具栏文字胶囊按钮（如「选集」「1080p」「字幕」「音轨」「1.0×」）。
///
/// 视觉胶囊高度 34–36dp（随文字缩放自然延展），外层保证至少 48dp 的纵横点击热区，
/// 悬停叠加 10% 亮雾、激活/按压叠加 16% 亮雾，获焦展示暖琥珀焦点环。
class PlayerPillButton extends StatefulWidget {
  /// 构建播放器暗透文字胶囊；[onPressed] 为 null 时按禁用态展示。
  const PlayerPillButton({
    super.key,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.icon,
    this.active = false,
    this.tabularFigures = false,
    this.focusNode,
    this.autofocus = false,
  });

  /// 胶囊内显示的中文或档位文案。
  final String label;

  /// 悬停提示与无障碍动作名称。
  final String tooltip;

  /// 点击或键盘激活回调。
  final VoidCallback? onPressed;

  /// 可选前置紧凑图标。
  final IconData? icon;

  /// 是否处于激活/非默认态（如已开字幕或非 1.0× 倍速）。
  final bool active;

  /// 是否启用等宽数字，避免倍速或档位文字宽度抖动。
  final bool tabularFigures;

  /// 外部焦点节点；未传入时由组件内部管理。
  final FocusNode? focusNode;

  /// 是否在挂载时自动获取键盘焦点。
  final bool autofocus;

  @override
  State<PlayerPillButton> createState() => _PlayerPillButtonState();
}

class _PlayerPillButtonState extends State<PlayerPillButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isEnabled => widget.onPressed != null;

  @override
  void didUpdateWidget(PlayerPillButton oldWidget) {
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
    final extras = context.luma;
    final theme = Theme.of(context);
    final pillRadius = BorderRadius.circular(LumaRadii.pill);

    final fillColor = _resolveFillColor(extras);
    final rimAlpha = !_isEnabled
        ? 0.06
        : widget.active
        ? 0.28
        : _hovered
        ? 0.22
        : 0.14;
    final foregroundColor = _isEnabled
        ? extras.onPlayerInk
        : extras.onPlayerInk.withValues(alpha: LumaOpacity.disabled);

    final textStyle =
        (theme.textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
          color: foregroundColor,
          fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
          fontFeatures: widget.tabularFigures
              ? const [FontFeature.tabularFigures()]
              : null,
        );

    final semanticsLabel = widget.label == widget.tooltip
        ? widget.tooltip
        : '${widget.tooltip}，${widget.label}';

    final visual = AnimatedContainer(
      duration: LumaMotion.forContext(context, LumaMotion.fast),
      curve: LumaMotion.standard,
      constraints: const BoxConstraints(
        minWidth: LumaLayout.minTapTarget,
        minHeight: LumaLayout.buttonHeightSmall,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: LumaSpacing.sm,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: pillRadius,
        border: Border.all(
          color: extras.onPlayerInk.withValues(alpha: rimAlpha),
          width: LumaStroke.hairline,
        ),
      ),
      foregroundDecoration: _focused
          ? BoxDecoration(
              borderRadius: pillRadius,
              border: Border.all(color: LumaColors.darkAccent, width: 2),
            )
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 16, color: foregroundColor),
            const SizedBox(width: LumaSpacing.xxs),
          ],
          Text(
            widget.label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          ),
        ],
      ),
    );

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: _isEnabled,
        selected: widget.active,
        label: semanticsLabel,
        excludeSemantics: true,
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
              if (_focused != value) setState(() => _focused = value);
            },
            child: MouseRegion(
              cursor: _isEnabled
                  ? SystemMouseCursors.click
                  : SystemMouseCursors.basic,
              onEnter: (_) {
                if (_isEnabled && !_hovered) setState(() => _hovered = true);
              },
              onExit: (_) {
                if (_hovered) setState(() => _hovered = false);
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
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: LumaLayout.minTapTarget,
                    minHeight: LumaLayout.minTapTarget,
                  ),
                  child: Center(widthFactor: 1, heightFactor: 1, child: visual),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 计算胶囊底色：默认暗透、悬停 10% 亮雾、按压/激活 16% 亮雾。
  Color _resolveFillColor(LumaExtras extras) {
    if (!_isEnabled) {
      return extras.playerInk.withValues(alpha: 0.28);
    }
    if (_pressed || widget.active) {
      return Color.alphaBlend(
        extras.onPlayerInk.withValues(alpha: _pressed ? 0.20 : 0.16),
        extras.playerInk.withValues(alpha: 0.52),
      );
    }
    if (_hovered) {
      return Color.alphaBlend(
        extras.onPlayerInk.withValues(alpha: 0.10),
        extras.playerInk.withValues(alpha: 0.48),
      );
    }
    return extras.playerInk.withValues(alpha: 0.42);
  }
}
