// 轻影自研筛选与标签芯片组件，取代 Material ChoiceChip / FilterChip / ActionChip。
// 协同 LumaSurfaces、LumaElevation 与 LumaMotion 渲染选中、浮起与移除态，
// 视觉高度 30dp（8dp 圆角）并统一补足至 48dp 触控热区，不持有筛选业务状态。
import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// 轻影 30dp 视觉高度筛选标签（8dp 圆角），适用于横向过滤条、排序开关与可移除标签。
///
/// 未选中时可按 [elevated] 在 `surfaces.sunken`（无阴影）与带 `controlBorder` 及
/// `control` 微影的浮起表面间切换；选中时可按 [accentSelected] 选择暖琥珀浅底或
/// `surfaces.primaryCta` 实色底。
class LumaPill extends StatefulWidget {
  /// 创建轻影筛选或标签芯片。
  const LumaPill({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.selected = false,
    this.elevated = false,
    this.accentSelected = false,
    this.enabled = true,
    this.onTap,
    this.onRemove,
    this.removeTooltip,
    this.focusNode,
    this.autofocus = false,
    this.focusBorderWidth = 2,
  });

  /// 胶囊文案。
  final String label;

  /// 可选前置图标。
  final IconData? icon;

  /// 可选后置图标；与 [onRemove] 共存时位于关闭图标左侧。
  final IconData? trailingIcon;

  /// 是否处于选中态。
  final bool selected;

  /// 未选中态是否采用带微描边与 `control` 微影的浮起表面。
  final bool elevated;

  /// 选中态是否使用 `surfaces.accentTint` 底配 `surfaces.accentText` 字。
  final bool accentSelected;

  /// 是否启用交互；为 false 时呈现 `surfaces.sunken` 底与 `surfaces.faint` 字。
  final bool enabled;

  /// 主体点击或键盘激活回调。
  final VoidCallback? onTap;

  /// 可选移除回调；非空时在胶囊右侧渲染关闭图标。
  final VoidCallback? onRemove;

  /// 移除按钮的语义与提示文案；为空时自动生成「移除 [label]」。
  final String? removeTooltip;

  /// 外部传入的焦点节点；未传入时由组件内部管理。
  final FocusNode? focusNode;

  /// 是否在挂载时自动获取焦点。
  final bool autofocus;

  /// 键盘焦点环线宽；普通端默认 2dp，TV 端可传 3dp。
  final double focusBorderWidth;

  @override
  State<LumaPill> createState() => _LumaPillState();
}

class _LumaPillState extends State<LumaPill> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;
  bool _removeHovered = false;
  bool _removePressed = false;
  bool _removeFocused = false;

  bool get _hasMainAction => widget.enabled && widget.onTap != null;
  bool get _hasRemoveAction => widget.enabled && widget.onRemove != null;

  /// 仅有移除回调时，点击整颗胶囊或键盘激活均直接触发移除。
  bool get _wholePillRemoves => !_hasMainAction && _hasRemoveAction;

  @override
  void didUpdateWidget(LumaPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _hovered = false;
      _pressed = false;
      _removeHovered = false;
      _removePressed = false;
    }
  }

  void _activateMain() {
    if (_hasMainAction) {
      widget.onTap?.call();
    } else if (_wholePillRemoves) {
      widget.onRemove?.call();
    }
  }

  void _activateRemove() {
    if (_hasRemoveAction) {
      widget.onRemove?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;

    final colors = _resolveColors(surfaces: surfaces, elevation: elevation);
    final pillRadius = BorderRadius.circular(LumaRadii.controlSmall);
    const verticalTapInset =
        (LumaLayout.minTapTarget - LumaLayout.buttonHeightSmall) / 2;

    final textStyle =
        (theme.textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
          color: colors.foreground,
          fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
        );

    final focusColor =
        colors.background.toARGB32() == surfaces.accent.toARGB32()
        ? surfaces.ink
        : surfaces.accent;

    // 当同时存在 onTap 与 onRemove 时，拆分为主区域与关闭按钮两个同级焦点/触控目标，
    // 两者共享下方 30dp 视觉圆角背景，同时各自享有完整 48dp 纵向触控热区。
    if (_hasMainAction && _hasRemoveAction) {
      return _buildSplitPill(
        surfaces: surfaces,
        colors: colors,
        pillRadius: pillRadius,
        verticalTapInset: verticalTapInset,
        textStyle: textStyle,
        focusColor: focusColor,
      );
    }

    final interactive = _hasMainAction || _wholePillRemoves;
    final removeLabel = widget.removeTooltip ?? '移除 ${widget.label}';

    final visual = AnimatedContainer(
      duration: LumaMotion.forContext(context, LumaMotion.fast),
      curve: LumaMotion.standard,
      constraints: const BoxConstraints(
        minWidth: LumaLayout.minTapTarget,
        minHeight: LumaLayout.buttonHeightSmall,
      ),
      padding: EdgeInsets.only(
        left: 10,
        right: widget.onRemove != null ? 8 : 10,
        top: 4,
        bottom: 4,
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
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 14, color: colors.foreground),
            const SizedBox(width: 5),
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
          if (widget.trailingIcon != null) ...[
            const SizedBox(width: 5),
            Icon(widget.trailingIcon, size: 14, color: colors.foreground),
          ],
          if (widget.onRemove != null) ...[
            const SizedBox(width: 5),
            Icon(Icons.close_rounded, size: 14, color: colors.foreground),
          ],
        ],
      ),
    );

    if (!interactive) {
      return Semantics(
        selected: widget.selected,
        enabled: widget.enabled,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: verticalTapInset),
          child: visual,
        ),
      );
    }

    return Semantics(
      button: true,
      enabled: true,
      selected: widget.selected,
      label: _wholePillRemoves ? removeLabel : null,
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activateMain();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _activateMain();
              return null;
            },
          ),
        },
        child: Focus(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          descendantsAreFocusable: false,
          onFocusChange: (value) {
            if (_focused != value) {
              setState(() => _focused = value);
            }
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) {
              if (!_hovered) setState(() => _hovered = true);
            },
            onExit: (_) {
              if (_hovered) setState(() => _hovered = false);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) {
                if (!_pressed) setState(() => _pressed = true);
              },
              onTapUp: (_) {
                if (_pressed) setState(() => _pressed = false);
              },
              onTapCancel: () {
                if (_pressed) setState(() => _pressed = false);
              },
              onTap: _activateMain,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: verticalTapInset),
                child: visual,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 构建同时具备主体点击与独立移除按钮的双目标胶囊。
  Widget _buildSplitPill({
    required LumaSurfaces surfaces,
    required _PillColors colors,
    required BorderRadius pillRadius,
    required double verticalTapInset,
    required TextStyle textStyle,
    required Color focusColor,
  }) {
    final removeLabel = widget.removeTooltip ?? '移除 ${widget.label}';
    final removeBg = _removePressed
        ? colors.foreground.withValues(alpha: 0.16)
        : _removeHovered
        ? colors.foreground.withValues(alpha: 0.10)
        : Colors.transparent;

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: verticalTapInset,
          bottom: verticalTapInset,
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: LumaMotion.forContext(context, LumaMotion.fast),
              curve: LumaMotion.standard,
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
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Semantics(
                container: true,
                button: true,
                enabled: true,
                selected: widget.selected,
                child: Actions(
                  actions: <Type, Action<Intent>>{
                    ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) {
                        _activateMain();
                        return null;
                      },
                    ),
                    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                      onInvoke: (_) {
                        _activateMain();
                        return null;
                      },
                    ),
                  },
                  child: Focus(
                    focusNode: widget.focusNode,
                    autofocus: widget.autofocus,
                    descendantsAreFocusable: false,
                    onFocusChange: (value) {
                      if (_focused != value) {
                        setState(() => _focused = value);
                      }
                    },
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) {
                        if (!_hovered) setState(() => _hovered = true);
                      },
                      onExit: (_) {
                        if (_hovered) setState(() => _hovered = false);
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (_) {
                          if (!_pressed) setState(() => _pressed = true);
                        },
                        onTapUp: (_) {
                          if (_pressed) setState(() => _pressed = false);
                        },
                        onTapCancel: () {
                          if (_pressed) setState(() => _pressed = false);
                        },
                        onTap: _activateMain,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: LumaLayout.minTapTarget,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.only(
                              left: 10,
                              right: 4,
                              top: 10,
                              bottom: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.icon != null) ...[
                                  Icon(
                                    widget.icon,
                                    size: 14,
                                    color: colors.foreground,
                                  ),
                                  const SizedBox(width: 5),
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
                                if (widget.trailingIcon != null) ...[
                                  const SizedBox(width: 5),
                                  Icon(
                                    widget.trailingIcon,
                                    size: 14,
                                    color: colors.foreground,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Tooltip(
              message: removeLabel,
              excludeFromSemantics: true,
              child: Semantics(
                container: true,
                button: true,
                enabled: true,
                label: removeLabel,
                child: Actions(
                  actions: <Type, Action<Intent>>{
                    ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) {
                        _activateRemove();
                        return null;
                      },
                    ),
                    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                      onInvoke: (_) {
                        _activateRemove();
                        return null;
                      },
                    ),
                  },
                  child: Focus(
                    descendantsAreFocusable: false,
                    onFocusChange: (value) {
                      if (_removeFocused != value) {
                        setState(() => _removeFocused = value);
                      }
                    },
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) {
                        if (!_removeHovered) {
                          setState(() => _removeHovered = true);
                        }
                      },
                      onExit: (_) {
                        if (_removeHovered) {
                          setState(() => _removeHovered = false);
                        }
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (_) {
                          if (!_removePressed) {
                            setState(() => _removePressed = true);
                          }
                        },
                        onTapUp: (_) {
                          if (_removePressed) {
                            setState(() => _removePressed = false);
                          }
                        },
                        onTapCancel: () {
                          if (_removePressed) {
                            setState(() => _removePressed = false);
                          }
                        },
                        onTap: _activateRemove,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: LumaLayout.minTapTarget,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Center(
                              child: AnimatedContainer(
                                duration: LumaMotion.forContext(
                                  context,
                                  LumaMotion.fast,
                                ),
                                curve: LumaMotion.standard,
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: removeBg,
                                  border: _removeFocused
                                      ? Border.all(
                                          color: focusColor,
                                          width: widget.focusBorderWidth,
                                        )
                                      : null,
                                ),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 13,
                                  color: colors.foreground,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 按选中态、高度策略与交互态计算胶囊颜色、边框与投影。
  _PillColors _resolveColors({
    required LumaSurfaces surfaces,
    required LumaElevation elevation,
  }) {
    if (!widget.enabled) {
      return _PillColors(
        background: surfaces.sunken,
        foreground: surfaces.faint,
        border: null,
        shadows: const [],
      );
    }

    if (widget.selected) {
      if (widget.accentSelected) {
        final base = surfaces.accentTint;
        final bg = _pressed
            ? Color.alphaBlend(surfaces.accent.withValues(alpha: 0.14), base)
            : _hovered
            ? Color.alphaBlend(surfaces.accent.withValues(alpha: 0.08), base)
            : base;
        return _PillColors(
          background: bg,
          foreground: surfaces.accentText,
          border: Border.all(
            color: surfaces.accent.withValues(alpha: 0.35),
            width: LumaStroke.hairline,
          ),
          shadows: const [],
        );
      }
      final base = surfaces.primaryCta;
      final bg = _pressed
          ? Color.lerp(base, Colors.black, 0.06)!
          : _hovered
          ? Color.lerp(base, Colors.white, 0.04)!
          : base;
      return _PillColors(
        background: bg,
        foreground: surfaces.onPrimaryCta,
        border: null,
        shadows: const [],
      );
    }

    if (widget.elevated) {
      final base = surfaces.isDark ? surfaces.surface : surfaces.raised;
      final bg = _pressed
          ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.08), base)
          : _hovered
          ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.04), base)
          : base;
      return _PillColors(
        background: bg,
        foreground: surfaces.ink,
        border: Border.all(
          color: surfaces.controlBorder,
          width: LumaStroke.hairline,
        ),
        shadows: _pressed ? const [] : elevation.control,
      );
    }

    final base = surfaces.sunken;
    final bg = _pressed
        ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.10), base)
        : _hovered
        ? Color.alphaBlend(surfaces.ink.withValues(alpha: 0.05), base)
        : base;
    return _PillColors(
      background: bg,
      foreground: surfaces.ink,
      border: null,
      shadows: const [],
    );
  }
}

class _PillColors {
  const _PillColors({
    required this.background,
    required this.foreground,
    required this.border,
    required this.shadows,
  });

  final Color background;
  final Color foreground;
  final BoxBorder? border;
  final List<BoxShadow> shadows;
}
