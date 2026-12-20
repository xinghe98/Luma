// 轻影自研菜单原语：替代 Material 弹出菜单与锚点菜单。
// 宽屏与 TV 展示 16dp 圆角 surfaces.raised 浮起菜单（支持方向键、Home/End、Enter/Space 与 Escape）；
// 窄屏（< 600dp）在 adaptiveSheetOnMobile 为 true 时自动回落至 showLumaChoiceSheet 底部抽屉。
// 与 luma_sheet.dart、LumaSurfaces、LumaElevation、AppScope、TvKeyBindings 协作。
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../core/theme.dart';
import '../interaction/tv_key_bindings.dart';
import 'luma_sheet.dart';

/// 窄屏回落为底部抽屉的视口宽度阈值，复用全站 600dp 断点。
const _menuSheetBreakpoint = LumaLayout.actionWidthBreakpoint;

/// 轻影菜单中的单个选项模型。
@immutable
class LumaMenuItem<T> {
  /// 创建一个菜单项；[selected] 为 true 时在右侧展示琥珀勾选标记，
  /// [destructive] 为 true 时改用错误语义色警示。
  const LumaMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.selected = false,
    this.destructive = false,
    this.description,
  });

  /// 选中后回传给 [LumaMenuButton.onSelected] 的值。
  final T value;

  /// 菜单项显示文案。
  final String label;

  /// 可选行首图标。
  final IconData? icon;

  /// 是否处于当前选中状态。
  final bool selected;

  /// 是否为破坏性/警示操作。
  final bool destructive;

  /// 可选说明文字，在窄屏回落为选择抽屉时展示于标题下方。
  final String? description;
}

/// 轻影自适应菜单按钮：替代 Material 默认弹出菜单与锚点菜单。
///
/// 通过 [builder] 自定义触发器，或直接传入 [child]（可选配 [tooltip]）使用默认 48dp 触发区。
/// 当 [adaptiveSheetOnMobile] 为 true 且视口宽 `< 600dp`（非 TV）时自动打开 [showLumaChoiceSheet]；
/// 宽屏则以触发器为锚点打开 16dp 圆角 [LumaSurfaces.raised] 浮起菜单，完整支持键鼠与方向键。
class LumaMenuButton<T> extends StatefulWidget {
  /// 构建自适应菜单按钮；必须提供 [builder] 或 [child] 之一。
  const LumaMenuButton({
    super.key,
    required this.items,
    required this.onSelected,
    this.builder,
    this.child,
    this.tooltip,
    this.sheetTitle,
    this.adaptiveSheetOnMobile = true,
    this.menuWidth,
    this.enabled = true,
    this.television,
    this.useRootNavigator = true,
  }) : assert(
         builder != null || child != null,
         'LumaMenuButton 必须提供 builder 或 child 之一',
       );

  /// 菜单展示的选项列表；为空时点击不弹出菜单。
  final List<LumaMenuItem<T>> items;

  /// 用户确认某个菜单项后的回调；取消关闭时不会触发。
  final ValueChanged<T> onSelected;

  /// 自定义触发器构建函数；调用传入的 `openMenu` 即可打开菜单。
  final Widget Function(BuildContext context, VoidCallback openMenu)? builder;

  /// 使用内置 48dp 交互触发壳时的子内容（与 [builder] 二选一）。
  final Widget? child;

  /// 悬停提示与无障碍语义标签；未提供 [sheetTitle] 时也作为窄屏抽屉标题兜底。
  final String? tooltip;

  /// 窄屏回落为底部选择抽屉时显示的标题。
  final String? sheetTitle;

  /// 窄屏（`< 600dp`）是否自动改为打开底部 [showLumaChoiceSheet]；默认开启。
  final bool adaptiveSheetOnMobile;

  /// 浮起菜单的固定宽度；为 null 时在 180–280dp 之间随内容自适应。
  final double? menuWidth;

  /// 是否允许打开菜单。
  final bool enabled;

  /// 是否强制按 TV 模式呈现；为空时从 [AppScope] 自动读取。
  final bool? television;

  /// 是否推入根部 [Navigator] 与根部 Overlay；默认 true，避免菜单展开时误点壳层导航。
  final bool useRootNavigator;

  @override
  State<LumaMenuButton<T>> createState() => _LumaMenuButtonState<T>();
}

class _LumaMenuButtonState<T> extends State<LumaMenuButton<T>> {
  final _anchorKey = GlobalKey();
  bool _opening = false;

  Future<void> _openMenu() async {
    if (!widget.enabled || widget.items.isEmpty || _opening) return;
    _opening = true;
    try {
      final isTelevision =
          widget.television ??
          (AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false);
      final viewportWidth = MediaQuery.sizeOf(context).width;
      final useMobileSheet =
          widget.adaptiveSheetOnMobile &&
          !isTelevision &&
          viewportWidth < _menuSheetBreakpoint;

      if (useMobileSheet) {
        final selected = widget.items
            .cast<LumaMenuItem<T>?>()
            .firstWhere((item) => item?.selected ?? false, orElse: () => null);
        final picked = await showLumaChoiceSheet<T>(
          context,
          title: widget.sheetTitle ?? widget.tooltip ?? '选择操作',
          selectedValue: selected?.value,
          television: false,
          useRootNavigator: widget.useRootNavigator,
          choices: [
            for (final item in widget.items)
              LumaChoiceOption<T>(
                value: item.value,
                label: item.label,
                icon: item.icon,
                description: item.description,
                destructive: item.destructive,
              ),
          ],
        );
        if (!mounted || picked == null) return;
        widget.onSelected(picked);
        return;
      }

      final navigator = Navigator.of(
        context,
        rootNavigator: widget.useRootNavigator,
      );
      final capturedThemes = InheritedTheme.capture(
        from: context,
        to: navigator.context,
      );
      final anchorRect = _resolveAnchorRect();
      final result = await navigator.push<_MenuSelection<T>>(
        _LumaMenuRoute<T>(
          items: widget.items,
          capturedThemes: capturedThemes,
          anchorRect: anchorRect,
          menuWidth: widget.menuWidth,
          isTelevision: isTelevision,
          enterDuration: LumaMotion.forContext(context, LumaMotion.fast),
          exitDuration: LumaMotion.forContext(
            context,
            const Duration(milliseconds: 120),
          ),
        ),
      );
      if (!mounted || result == null) return;
      widget.onSelected(result.value);
    } finally {
      _opening = false;
    }
  }

  /// 计算触发器相对于目标 Overlay 的坐标矩形，用于浮起菜单定位与边界防裁切。
  Rect _resolveAnchorRect() {
    final anchorBox =
        _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(
              context,
              rootOverlay: widget.useRootNavigator,
            ).context.findRenderObject()
            as RenderBox?;
    if (anchorBox == null || !anchorBox.hasSize) {
      final size = MediaQuery.sizeOf(context);
      return Rect.fromCenter(
        center: size.center(Offset.zero),
        width: 0,
        height: 0,
      );
    }
    final offset = anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    return offset & anchorBox.size;
  }

  @override
  Widget build(BuildContext context) {
    Widget trigger;
    if (widget.builder != null) {
      trigger = widget.builder!(context, _openMenu);
    } else {
      trigger = _LumaMenuDefaultTrigger(
        enabled: widget.enabled && widget.items.isNotEmpty,
        label: widget.tooltip,
        onPressed: _openMenu,
        child: widget.child!,
      );
    }
    if (widget.tooltip != null &&
        widget.tooltip!.isNotEmpty &&
        widget.builder == null) {
      trigger = Tooltip(message: widget.tooltip!, child: trigger);
    }
    return KeyedSubtree(key: _anchorKey, child: trigger);
  }
}

/// 区分「选中了 null 值」与「取消菜单（返回 null）」的内部包装器。
class _MenuSelection<T> {
  const _MenuSelection(this.value);

  final T value;
}

class _LumaMenuDefaultTrigger extends StatefulWidget {
  const _LumaMenuDefaultTrigger({
    required this.enabled,
    required this.onPressed,
    required this.child,
    this.label,
  });

  final bool enabled;
  final VoidCallback onPressed;
  final Widget child;
  final String? label;

  @override
  State<_LumaMenuDefaultTrigger> createState() =>
      _LumaMenuDefaultTriggerState();
}

class _LumaMenuDefaultTriggerState extends State<_LumaMenuDefaultTrigger> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final radius = BorderRadius.circular(LumaRadii.control);
    final fillColor = !widget.enabled
        ? Colors.transparent
        : _pressed
        ? surfaces.ink.withValues(alpha: LumaOpacity.pressed)
        : _hovered
        ? surfaces.ink.withValues(alpha: LumaOpacity.hover)
        : Colors.transparent;

    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        mouseCursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onFocusChange: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.enabled) widget.onPressed();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              if (widget.enabled) widget.onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onPressed : null,
          onTapDown: widget.enabled
              ? (_) => setState(() => _pressed = true)
              : null,
          onTapUp: widget.enabled
              ? (_) => setState(() => _pressed = false)
              : null,
          onTapCancel: widget.enabled
              ? () => setState(() => _pressed = false)
              : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: LumaLayout.minTapTarget,
              minHeight: LumaLayout.minTapTarget,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: AnimatedContainer(
                duration: LumaMotion.forContext(context, LumaMotion.fast),
                curve: LumaMotion.standard,
                constraints: const BoxConstraints(
                  minWidth: LumaLayout.iconButtonSize,
                  minHeight: LumaLayout.iconButtonSize,
                ),
                padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.xs),
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: radius,
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: _focused && widget.enabled
                      ? Border.all(color: surfaces.accent, width: 2)
                      : null,
                ),
                child: Center(widthFactor: 1, child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LumaMenuRoute<T> extends PopupRoute<_MenuSelection<T>> {
  _LumaMenuRoute({
    required this.items,
    required this.capturedThemes,
    required this.anchorRect,
    required this.menuWidth,
    required this.isTelevision,
    required this.enterDuration,
    required this.exitDuration,
  });

  final List<LumaMenuItem<T>> items;
  final CapturedThemes capturedThemes;
  final Rect anchorRect;
  final double? menuWidth;
  final bool isTelevision;
  final Duration enterDuration;
  final Duration exitDuration;

  final FocusScopeNode _menuFocusScope = FocusScopeNode(
    debugLabel: 'luma-menu-scope',
  );

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => '关闭菜单';

  @override
  Color get barrierColor => Colors.transparent;

  @override
  Duration get transitionDuration => enterDuration;

  @override
  Duration get reverseTransitionDuration => exitDuration;

  @override
  bool didPop(_MenuSelection<T>? result) {
    if (_menuFocusScope.hasFocus) {
      _menuFocusScope.unfocus();
    }
    return super.didPop(result);
  }

  @override
  void dispose() {
    _menuFocusScope.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final safePadding = MediaQuery.paddingOf(context);
    Widget popup = _LumaMenuPopup<T>(
      items: items,
      menuWidth: menuWidth,
      isTelevision: isTelevision,
      focusScopeNode: _menuFocusScope,
      onDismiss: () => Navigator.of(context).pop(),
      onSelect: (value) => Navigator.of(context).pop(_MenuSelection<T>(value)),
    );
    if (isTelevision) {
      popup = TvKeyBindings(child: popup);
    }

    return capturedThemes.wrap(
      CustomSingleChildLayout(
        delegate: _LumaMenuPositionDelegate(
          anchorRect: anchorRect,
          safePadding: safePadding,
        ),
        child: popup,
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: LumaMotion.standard,
      reverseCurve: LumaMotion.exit,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
        alignment: Alignment.topCenter,
        child: child,
      ),
    );
  }
}

class _LumaMenuPositionDelegate extends SingleChildLayoutDelegate {
  const _LumaMenuPositionDelegate({
    required this.anchorRect,
    required this.safePadding,
  });

  final Rect anchorRect;
  final EdgeInsets safePadding;

  static const _edgeMargin = LumaSpacing.sm;
  static const _anchorGap = 6.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.max(
      0.0,
      constraints.maxWidth - safePadding.horizontal - _edgeMargin * 2,
    );
    final maxHeight = math.max(
      0.0,
      (constraints.maxHeight - safePadding.vertical - _edgeMargin * 2) * 0.72,
    );
    return BoxConstraints.loose(Size(maxWidth, maxHeight));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minX = safePadding.left + _edgeMargin;
    final maxX = math.max(
      minX,
      size.width - safePadding.right - _edgeMargin - childSize.width,
    );
    var x = anchorRect.left;
    // 默认与触发器左对齐；若右侧空间不足则与触发器右缘对齐并夹紧到安全区内。
    if (x + childSize.width > size.width - safePadding.right - _edgeMargin) {
      x = anchorRect.right - childSize.width;
    }
    x = x.clamp(minX, maxX);

    final minY = safePadding.top + _edgeMargin;
    final maxY = math.max(
      minY,
      size.height - safePadding.bottom - _edgeMargin - childSize.height,
    );
    var y = anchorRect.bottom + _anchorGap;
    // 下方放不下时优先翻到触发器上方，仍不足则夹紧在可视区域内。
    if (y + childSize.height > size.height - safePadding.bottom - _edgeMargin) {
      final aboveY = anchorRect.top - _anchorGap - childSize.height;
      if (aboveY >= minY) {
        y = aboveY;
      }
    }
    y = y.clamp(minY, maxY);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_LumaMenuPositionDelegate oldDelegate) =>
      anchorRect != oldDelegate.anchorRect ||
      safePadding != oldDelegate.safePadding;
}

class _MenuMoveIntent extends Intent {
  const _MenuMoveIntent(this.delta);

  final int delta;
}

class _MenuEdgeIntent extends Intent {
  const _MenuEdgeIntent({required this.first});

  final bool first;
}

class _LumaMenuPopup<T> extends StatefulWidget {
  const _LumaMenuPopup({
    required this.items,
    required this.menuWidth,
    required this.isTelevision,
    required this.focusScopeNode,
    required this.onDismiss,
    required this.onSelect,
  });

  final List<LumaMenuItem<T>> items;
  final double? menuWidth;
  final bool isTelevision;
  final FocusScopeNode focusScopeNode;
  final VoidCallback onDismiss;
  final ValueChanged<T> onSelect;

  @override
  State<_LumaMenuPopup<T>> createState() => _LumaMenuPopupState<T>();
}

class _LumaMenuPopupState<T> extends State<_LumaMenuPopup<T>> {
  late final List<FocusNode> _itemNodes;
  late final List<GlobalKey> _itemKeys;
  late final int _initialIndex;

  @override
  void initState() {
    super.initState();
    _itemNodes = [
      for (var i = 0; i < widget.items.length; i++)
        FocusNode(debugLabel: 'luma-menu-item-$i'),
    ];
    _itemKeys = [for (var i = 0; i < widget.items.length; i++) GlobalKey()];
    final selectedIdx = widget.items.indexWhere((item) => item.selected);
    _initialIndex = selectedIdx >= 0 ? selectedIdx : 0;
  }

  @override
  void dispose() {
    for (final node in _itemNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _moveFocus(int delta) {
    if (_itemNodes.isEmpty) return;
    final current = _itemNodes.indexWhere((node) => node.hasFocus);
    final next = current < 0
        ? (delta > 0 ? 0 : _itemNodes.length - 1)
        : (current + delta) % _itemNodes.length;
    _focusIndex(next);
  }

  void _focusIndex(int index) {
    if (index < 0 || index >= _itemNodes.length) return;
    _itemNodes[index].requestFocus();
    final ctx = _itemKeys[index].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final radius = BorderRadius.circular(LumaRadii.large);
    final hasAnySelected = widget.items.any((item) => item.selected);
    final resolvedMinWidth = widget.menuWidth ?? 188.0;
    final resolvedMaxWidth = widget.menuWidth ?? 280.0;

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
          SingleActivator(LogicalKeyboardKey.arrowDown): _MenuMoveIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _MenuMoveIntent(-1),
          SingleActivator(LogicalKeyboardKey.home): _MenuEdgeIntent(
            first: true,
          ),
          SingleActivator(LogicalKeyboardKey.end): _MenuEdgeIntent(
            first: false,
          ),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                widget.onDismiss();
                return null;
              },
            ),
            _MenuMoveIntent: CallbackAction<_MenuMoveIntent>(
              onInvoke: (intent) {
                _moveFocus(intent.delta);
                return null;
              },
            ),
            _MenuEdgeIntent: CallbackAction<_MenuEdgeIntent>(
              onInvoke: (intent) {
                _focusIndex(intent.first ? 0 : _itemNodes.length - 1);
                return null;
              },
            ),
          },
          child: FocusScope(
            node: widget.focusScopeNode,
            autofocus: true,
            child: DecoratedBox(
              key: const ValueKey('luma-menu-popup'),
              decoration: BoxDecoration(
                color: surfaces.raised,
                borderRadius: radius,
                border: surfaces.isDark
                    ? Border.all(
                        color: surfaces.raisedBorder,
                        width: LumaStroke.hairline,
                      )
                    : null,
                boxShadow: elevation.float,
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Material(
                  type: MaterialType.transparency,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(6),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: resolvedMinWidth,
                        maxWidth: resolvedMaxWidth,
                      ),
                      child: IntrinsicWidth(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < widget.items.length; i++)
                              _LumaMenuRow<T>(
                                key: _itemKeys[i],
                                item: widget.items[i],
                                focusNode: _itemNodes[i],
                                autofocus: i == _initialIndex,
                                reserveTrailingSlot: hasAnySelected,
                                isTelevision: widget.isTelevision,
                                onTap: () =>
                                    widget.onSelect(widget.items[i].value),
                              ),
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
      ),
    );
  }
}

class _LumaMenuRow<T> extends StatefulWidget {
  const _LumaMenuRow({
    super.key,
    required this.item,
    required this.focusNode,
    required this.autofocus,
    required this.reserveTrailingSlot,
    required this.isTelevision,
    required this.onTap,
  });

  final LumaMenuItem<T> item;
  final FocusNode focusNode;
  final bool autofocus;
  final bool reserveTrailingSlot;
  final bool isTelevision;
  final VoidCallback onTap;

  @override
  State<_LumaMenuRow<T>> createState() => _LumaMenuRowState<T>();
}

class _LumaMenuRowState<T> extends State<_LumaMenuRow<T>> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final item = widget.item;
    final radius = BorderRadius.circular(LumaRadii.small);
    final focusStroke = widget.isTelevision
        ? LumaTvLayout.focusStroke
        : LumaStroke.focused;

    final fillColor = _pressed
        ? (item.destructive
              ? scheme.error.withValues(alpha: 0.14)
              : surfaces.ink.withValues(alpha: LumaOpacity.pressed))
        : (_hovered || _focused)
        ? (item.destructive
              ? scheme.error.withValues(alpha: 0.08)
              : surfaces.ink.withValues(alpha: LumaOpacity.hover))
        : Colors.transparent;

    final iconColor = item.destructive
        ? scheme.error
        : item.selected
        ? surfaces.accentText
        : surfaces.muted;
    final labelColor = item.destructive ? scheme.error : surfaces.ink;

    return Semantics(
      button: true,
      selected: item.selected,
      label: item.label,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: SystemMouseCursors.click,
        onFocusChange: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          // 48dp 触控热区内嵌 ≥44dp 视觉高亮行，满足桌面紧凑感与跨端热区护栏。
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: LumaLayout.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: AnimatedContainer(
                duration: LumaMotion.forContext(context, LumaMotion.fast),
                curve: LumaMotion.standard,
                constraints: const BoxConstraints(
                  minHeight: LumaLayout.buttonHeight,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: LumaSpacing.sm,
                  vertical: LumaSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: radius,
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: _focused
                      ? Border.all(
                          color: item.destructive
                              ? scheme.error
                              : surfaces.accent,
                          width: focusStroke,
                        )
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.icon != null) ...[
                      Icon(
                        item.icon,
                        size: LumaIconSize.status,
                        color: iconColor,
                      ),
                      const SizedBox(width: LumaSpacing.sm - 2),
                    ],
                    Expanded(
                      child: Text(
                        item.label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: item.selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: labelColor,
                        ),
                      ),
                    ),
                    if (widget.reserveTrailingSlot) ...[
                      const SizedBox(width: LumaSpacing.xs),
                      SizedBox(
                        width: LumaIconSize.status,
                        child: item.selected
                            ? Icon(
                                Icons.check_rounded,
                                size: LumaIconSize.status,
                                color: item.destructive
                                    ? scheme.error
                                    : surfaces.accent,
                              )
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
