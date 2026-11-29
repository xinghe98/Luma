// 轻影统一弹层原语：窄屏呈现底部抽屉、宽屏与 TV 呈现居中大圆角弹窗，
// 承载通用容器 showLumaSheet、单选弹层 showLumaChoiceSheet 与确认弹层 showLumaConfirmSheet。
// 与 LumaSurfaces、LumaElevation、AppScope、TvKeyBindings 协作，退出时同步清理遮罩、焦点与键盘。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../core/theme.dart';
import '../interaction/tv_key_bindings.dart';

/// 居中弹窗与底部抽屉切换的视口宽度阈值，复用全站 600dp 断点。
const _sheetDialogBreakpoint = LumaLayout.actionWidthBreakpoint;

/// 打开轻影统一弹层：宽屏（`>= 600dp`）或 TV 呈现居中大圆角弹窗，窄屏呈现底部抽屉。
///
/// 使用 [LumaSurfaces.raised] 表面配合浅色暖墨弥散阴影或深色微弱高光描边；
/// 默认推入根部 [Navigator]（[useRootNavigator] = true），确保在多分支壳层下遮罩完整覆盖
/// 底栏与侧栏，避免切 Tab 导致弹层与状态残留；同时捕获局部 [InheritedTheme] 保持主题一致。
/// 当 [dismissible] 为 true 时支持点击遮罩、系统返回键与 Escape 键关闭，
/// TV 端自动包裹 [TvKeyBindings]。返回由内容调用 `Navigator.pop` 传入的结果，取消返回 null。
Future<T?> showLumaSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  String? subtitle,
  double desktopMaxWidth = 480,
  bool dismissible = true,
  bool showCloseButton = true,
  bool? television,
  EdgeInsetsGeometry? contentPadding,
  bool useRootNavigator = true,
}) {
  final isTelevision =
      television ??
      (AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false);
  final surfaces = context.lumaSurfaces;
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final capturedThemes = InheritedTheme.capture(
    from: context,
    to: navigator.context,
  );
  final route = _LumaSheetRoute<T>(
    builder: builder,
    capturedThemes: capturedThemes,
    title: title,
    subtitle: subtitle,
    desktopMaxWidth: desktopMaxWidth,
    dismissible: dismissible,
    showCloseButton: showCloseButton,
    isTelevision: isTelevision,
    contentPadding: contentPadding,
    barrierScrimColor: LumaColors.scrim.withValues(
      alpha: surfaces.isDark ? 0.62 : 0.40,
    ),
    enterDuration: LumaMotion.forContext(context, LumaMotion.normal),
    exitDuration: LumaMotion.forContext(context, LumaMotion.fast),
  );
  return navigator.push<T>(route);
}

/// 单选弹层中的一个可选项描述模型。
@immutable
class LumaChoiceOption<T> {
  /// 构造一个单选条目；[icon] 非空时在行首渲染软底图标井。
  const LumaChoiceOption({
    required this.value,
    required this.label,
    this.icon,
    this.description,
    this.destructive = false,
  });

  /// 选中后回传给调用方的语义值。
  final T value;

  /// 选项主标题。
  final String label;

  /// 可选行首图标；为空时不渲染图标井。
  final IconData? icon;

  /// 可选辅助说明，紧贴主标题下方换行展示。
  final String? description;

  /// 是否为警示/破坏性选项；为 true 时使用错误语义色提示。
  final bool destructive;
}

/// 基于 [showLumaSheet] 打开单选列表弹层，返回用户选中的值；取消或退出返回 null。
///
/// 每项采用自定义行容器与软底图标井，选中项右侧展示晨光琥珀勾选标记；
/// TV 端自动聚焦当前选中项（无选中项时聚焦首项）并在首帧滚动至可见位置。
Future<T?> showLumaChoiceSheet<T>(
  BuildContext context, {
  required String title,
  String? supportingText,
  required T? selectedValue,
  required List<LumaChoiceOption<T>> choices,
  bool? television,
  bool useRootNavigator = true,
}) {
  final isTelevision =
      television ??
      (AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false);
  return showLumaSheet<T>(
    context,
    title: title,
    subtitle: supportingText,
    television: isTelevision,
    useRootNavigator: useRootNavigator,
    contentPadding: const EdgeInsets.fromLTRB(
      LumaSpacing.md,
      LumaSpacing.xs,
      LumaSpacing.md,
      LumaSpacing.lg,
    ),
    builder: (sheetContext) => _LumaChoiceList<T>(
      choices: choices,
      selectedValue: selectedValue,
      isTelevision: isTelevision,
      onSelected: (value) => Navigator.of(sheetContext).pop(value),
    ),
  );
}

/// 基于 [showLumaSheet] 打开确认弹层，主确认胶囊钮返回 true，取消或 Escape/返回键返回 false。
///
/// [destructive] 为 true 时确认按钮使用错误语义色；TV 端默认将初始焦点落在取消钮以防误触。
Future<bool> showLumaConfirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = '取消',
  bool destructive = false,
  bool? television,
  bool useRootNavigator = true,
}) async {
  final isTelevision =
      television ??
      (AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false);
  final result = await showLumaSheet<bool>(
    context,
    title: title,
    desktopMaxWidth: isTelevision ? 560 : 480,
    television: isTelevision,
    useRootNavigator: useRootNavigator,
    builder: (sheetContext) => _LumaConfirmBody(
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      isTelevision: isTelevision,
      onCancel: () => Navigator.of(sheetContext).pop(false),
      onConfirm: () => Navigator.of(sheetContext).pop(true),
    ),
  );
  return result ?? false;
}

class _LumaSheetRoute<T> extends PopupRoute<T> {
  _LumaSheetRoute({
    required this.builder,
    required this.capturedThemes,
    required this.title,
    required this.subtitle,
    required this.desktopMaxWidth,
    required this.dismissible,
    required this.showCloseButton,
    required this.isTelevision,
    required this.contentPadding,
    required this.barrierScrimColor,
    required this.enterDuration,
    required this.exitDuration,
  });

  final WidgetBuilder builder;
  final CapturedThemes capturedThemes;
  final String? title;
  final String? subtitle;
  final double desktopMaxWidth;
  final bool dismissible;
  final bool showCloseButton;
  final bool isTelevision;
  final EdgeInsetsGeometry? contentPadding;
  final Color barrierScrimColor;
  final Duration enterDuration;
  final Duration exitDuration;

  final FocusScopeNode _sheetFocusScope = FocusScopeNode(
    debugLabel: 'luma-sheet-scope',
  );

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => dismissible ? '关闭弹层' : null;

  @override
  Color? get barrierColor => barrierScrimColor;

  @override
  Duration get transitionDuration => enterDuration;

  @override
  Duration get reverseTransitionDuration => exitDuration;

  @override
  bool didPop(T? result) {
    // 退场前立刻卸除弹层内的输入焦点，防止软键盘或旧焦点残留。
    if (_sheetFocusScope.hasFocus) {
      _sheetFocusScope.unfocus();
    }
    return super.didPop(result);
  }

  @override
  void dispose() {
    _sheetFocusScope.dispose();
    super.dispose();
  }

  bool _isDialogLayout(BuildContext context) =>
      isTelevision ||
      MediaQuery.sizeOf(context).width >= _sheetDialogBreakpoint;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final isDialog = _isDialogLayout(context);
    final panel = _LumaSheetSurface(
      title: title,
      subtitle: subtitle,
      desktopMaxWidth: desktopMaxWidth,
      dismissible: dismissible,
      showCloseButton: showCloseButton,
      isDialog: isDialog,
      isTelevision: isTelevision,
      contentPadding: contentPadding,
      onClose: () => _closeRoute(context),
      child: Builder(builder: builder),
    );

    Widget content = PopScope(
      canPop: dismissible,
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                if (dismissible) _closeRoute(context);
                return null;
              },
            ),
          },
          child: FocusScope(
            node: _sheetFocusScope,
            autofocus: true,
            child: panel,
          ),
        ),
      ),
    );

    if (isTelevision) {
      content = TvKeyBindings(child: content);
    }

    return capturedThemes.wrap(
      AnimatedPadding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        duration: LumaMotion.forContext(context, LumaMotion.fast),
        curve: LumaMotion.standard,
        child: isDialog
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(LumaSpacing.lg),
                  child: Center(child: content),
                ),
              )
            : Align(alignment: Alignment.bottomCenter, child: content),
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
    final isDialog = _isDialogLayout(context);
    final curved = CurvedAnimation(
      parent: animation,
      curve: LumaMotion.standard,
      reverseCurve: LumaMotion.exit,
    );
    if (isDialog) {
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    }
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(curved),
      child: child,
    );
  }

  void _closeRoute(BuildContext context) {
    if (_sheetFocusScope.hasFocus) {
      _sheetFocusScope.unfocus();
    }
    Navigator.of(context).pop();
  }
}

class _LumaSheetSurface extends StatelessWidget {
  const _LumaSheetSurface({
    required this.title,
    required this.subtitle,
    required this.desktopMaxWidth,
    required this.dismissible,
    required this.showCloseButton,
    required this.isDialog,
    required this.isTelevision,
    required this.contentPadding,
    required this.onClose,
    required this.child,
  });

  final String? title;
  final String? subtitle;
  final double desktopMaxWidth;
  final bool dismissible;
  final bool showCloseButton;
  final bool isDialog;
  final bool isTelevision;
  final EdgeInsetsGeometry? contentPadding;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final viewport = MediaQuery.sizeOf(context);
    final borderRadius = isDialog
        ? BorderRadius.circular(LumaRadii.extraLarge)
        : const BorderRadius.vertical(
            top: Radius.circular(LumaRadii.extraLarge),
          );
    final hasHeader =
        (title != null && title!.isNotEmpty) ||
        (subtitle != null && subtitle!.isNotEmpty) ||
        showCloseButton;

    final effectivePadding =
        contentPadding ??
        EdgeInsets.fromLTRB(
          LumaSpacing.lg,
          hasHeader ? LumaSpacing.xs : LumaSpacing.lg,
          LumaSpacing.lg,
          LumaSpacing.lg,
        );

    final inner = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isDialog)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragEnd: dismissible
                ? (details) {
                    if ((details.primaryVelocity ?? 0) > 360) {
                      onClose();
                    }
                  }
                : null,
            child: Padding(
              padding: const EdgeInsets.only(
                top: LumaSpacing.sm,
                bottom: LumaSpacing.xxs,
              ),
              child: Center(
                child: Container(
                  key: const ValueKey('luma-sheet-handle'),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: surfaces.faint.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(LumaRadii.pill),
                  ),
                ),
              ),
            ),
          ),
        if (hasHeader)
          Padding(
            padding: EdgeInsets.fromLTRB(
              LumaSpacing.lg,
              isDialog ? LumaSpacing.lg : LumaSpacing.sm,
              showCloseButton ? LumaSpacing.sm : LumaSpacing.lg,
              LumaSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: showCloseButton ? 8 : 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null && title!.isNotEmpty)
                          Text(
                            title!,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: surfaces.ink,
                            ),
                          ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: LumaSpacing.xxs),
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: surfaces.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (showCloseButton)
                  _LumaSheetCloseButton(
                    isTelevision: isTelevision,
                    onPressed: onClose,
                  ),
              ],
            ),
          ),
        Flexible(
          child: SingleChildScrollView(padding: effectivePadding, child: child),
        ),
      ],
    );

    final constraints = isDialog
        ? BoxConstraints(
            maxWidth: desktopMaxWidth,
            maxHeight: viewport.height * 0.85,
          )
        : BoxConstraints(
            minWidth: viewport.width,
            maxWidth: viewport.width,
            maxHeight: viewport.height * 0.88,
          );

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: title,
      child: ConstrainedBox(
        constraints: constraints,
        child: DecoratedBox(
          key: ValueKey(isDialog ? 'luma-sheet-dialog' : 'luma-sheet-bottom'),
          decoration: BoxDecoration(
            color: surfaces.raised,
            borderRadius: borderRadius,
            border: surfaces.isDark
                ? Border.all(
                    color: surfaces.raisedBorder,
                    width: LumaStroke.hairline,
                  )
                : null,
            boxShadow: elevation.float,
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Material(
              type: MaterialType.transparency,
              child: isDialog ? inner : SafeArea(top: false, child: inner),
            ),
          ),
        ),
      ),
    );
  }
}

/// 弹层右上角 48dp 触控区的圆形关闭按钮，不依赖 Material IconButton。
class _LumaSheetCloseButton extends StatefulWidget {
  const _LumaSheetCloseButton({
    required this.isTelevision,
    required this.onPressed,
  });

  final bool isTelevision;
  final VoidCallback onPressed;

  @override
  State<_LumaSheetCloseButton> createState() => _LumaSheetCloseButtonState();
}

class _LumaSheetCloseButtonState extends State<_LumaSheetCloseButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final fillColor = _pressed
        ? surfaces.ink.withValues(alpha: LumaOpacity.pressed)
        : _hovered
        ? surfaces.ink.withValues(alpha: LumaOpacity.hover)
        : surfaces.sunken.withValues(alpha: 0.72);
    final strokeWidth = widget.isTelevision ? LumaTvLayout.focusStroke : 2.0;

    return Tooltip(
      message: '关闭',
      child: Semantics(
        button: true,
        label: '关闭',
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onFocusChange: (value) => setState(() => _focused = value),
          onShowHoverHighlight: (value) => setState(() => _hovered = value),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed();
                return null;
              },
            ),
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) {
                widget.onPressed();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: SizedBox(
              width: LumaLayout.minTapTarget,
              height: LumaLayout.minTapTarget,
              child: Center(
                child: AnimatedContainer(
                  duration: LumaMotion.forContext(context, LumaMotion.fast),
                  curve: LumaMotion.standard,
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fillColor,
                  ),
                  foregroundDecoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: _focused
                        ? Border.all(
                            color: surfaces.accent,
                            width: strokeWidth,
                          )
                        : null,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: LumaIconSize.compact,
                    color: _hovered ? surfaces.ink : surfaces.muted,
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

class _LumaChoiceList<T> extends StatefulWidget {
  const _LumaChoiceList({
    required this.choices,
    required this.selectedValue,
    required this.isTelevision,
    required this.onSelected,
  });

  final List<LumaChoiceOption<T>> choices;
  final T? selectedValue;
  final bool isTelevision;
  final ValueChanged<T> onSelected;

  @override
  State<_LumaChoiceList<T>> createState() => _LumaChoiceListState<T>();
}

class _LumaChoiceListState<T> extends State<_LumaChoiceList<T>> {
  final _focusedItemKey = GlobalKey();

  int get _autofocusIndex {
    if (!widget.isTelevision || widget.choices.isEmpty) return -1;
    final idx = widget.choices.indexWhere(
      (choice) => choice.value == widget.selectedValue,
    );
    return idx >= 0 ? idx : 0;
  }

  @override
  void initState() {
    super.initState();
    if (_autofocusIndex >= 0) {
      // TV 自动聚焦不触发滚动，首帧完成后把默认选中项滚入可视区。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = _focusedItemKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetAutofocus = _autofocusIndex;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < widget.choices.length; i++) ...[
          if (i > 0) const SizedBox(height: LumaSpacing.xxs),
          _LumaChoiceRow<T>(
            key: i == targetAutofocus ? _focusedItemKey : null,
            option: widget.choices[i],
            selected: widget.choices[i].value == widget.selectedValue,
            autofocus: i == targetAutofocus,
            isTelevision: widget.isTelevision,
            onTap: () => widget.onSelected(widget.choices[i].value),
          ),
        ],
      ],
    );
  }
}

class _LumaChoiceRow<T> extends StatefulWidget {
  const _LumaChoiceRow({
    super.key,
    required this.option,
    required this.selected,
    required this.autofocus,
    required this.isTelevision,
    required this.onTap,
  });

  final LumaChoiceOption<T> option;
  final bool selected;
  final bool autofocus;
  final bool isTelevision;
  final VoidCallback onTap;

  @override
  State<_LumaChoiceRow<T>> createState() => _LumaChoiceRowState<T>();
}

class _LumaChoiceRowState<T> extends State<_LumaChoiceRow<T>> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final option = widget.option;
    final radius = BorderRadius.circular(LumaRadii.large);
    final minHeight = widget.isTelevision
        ? LumaTvLayout.controlMinHeight
        : 52.0;
    final focusStroke = widget.isTelevision ? LumaTvLayout.focusStroke : 2.0;

    final baseFill = widget.selected
        ? surfaces.sunken.withValues(alpha: 0.65)
        : Colors.transparent;
    final fillColor = _pressed
        ? (option.destructive
              ? scheme.error.withValues(alpha: 0.14)
              : surfaces.ink.withValues(alpha: LumaOpacity.pressed))
        : _hovered
        ? (option.destructive
              ? scheme.error.withValues(alpha: 0.08)
              : surfaces.ink.withValues(alpha: LumaOpacity.hover))
        : baseFill;

    final iconWellFill = option.destructive
        ? scheme.error.withValues(alpha: 0.12)
        : widget.selected
        ? surfaces.accentTint
        : surfaces.sunken;
    final iconColor = option.destructive
        ? scheme.error
        : widget.selected
        ? surfaces.accentText
        : surfaces.muted;
    final titleColor = option.destructive ? scheme.error : surfaces.ink;

    return Semantics(
      button: true,
      selected: widget.selected,
      label: option.description == null
          ? option.label
          : '${option.label}，${option.description}',
      child: FocusableActionDetector(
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
          child: AnimatedContainer(
            duration: LumaMotion.forContext(context, LumaMotion.fast),
            curve: LumaMotion.standard,
            constraints: BoxConstraints(minHeight: minHeight),
            padding: const EdgeInsets.symmetric(
              horizontal: LumaSpacing.sm,
              vertical: LumaSpacing.xs + 2,
            ),
            decoration: BoxDecoration(color: fillColor, borderRadius: radius),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: _focused
                  ? Border.all(
                      color: option.destructive
                          ? scheme.error
                          : surfaces.accent,
                      width: focusStroke,
                    )
                  : null,
            ),
            child: Row(
              children: [
                if (option.icon != null) ...[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: iconWellFill,
                      borderRadius: BorderRadius.circular(LumaRadii.small),
                    ),
                    child: Icon(
                      option.icon,
                      size: LumaIconSize.compact,
                      color: iconColor,
                    ),
                  ),
                  const SizedBox(width: LumaSpacing.sm),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: widget.selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: titleColor,
                        ),
                      ),
                      if (option.description != null &&
                          option.description!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          option.description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: surfaces.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: LumaSpacing.xs),
                SizedBox(
                  width: LumaIconSize.action,
                  child: widget.selected
                      ? Icon(
                          Icons.check_rounded,
                          size: LumaIconSize.compact,
                          color: option.destructive
                              ? scheme.error
                              : surfaces.accent,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LumaConfirmBody extends StatelessWidget {
  const _LumaConfirmBody({
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
    required this.isTelevision,
    required this.onCancel,
    required this.onConfirm,
  });

  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final bool isTelevision;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final isDialog =
        isTelevision ||
        MediaQuery.sizeOf(context).width >= _sheetDialogBreakpoint;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(color: surfaces.muted),
        ),
        const SizedBox(height: LumaSpacing.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final scaledFont = MediaQuery.textScalerOf(context).scale(14);
            // 宽屏与 TV 弹窗由 Wrap 按真实宽度自适应排布，保留大字号下取消/确认左右方向键切换。
            final stackVertically =
                !isDialog && (constraints.maxWidth < 280 || scaledFont > 22);
            final expandButtons = stackVertically || !isDialog;
            final cancelButton = _LumaSheetPillButton(
              label: cancelLabel,
              backgroundColor: surfaces.sunken,
              foregroundColor: surfaces.ink,
              autofocus: isTelevision,
              isTelevision: isTelevision,
              expand: expandButtons,
              onPressed: onCancel,
            );
            final confirmButton = _LumaSheetPillButton(
              label: confirmLabel,
              backgroundColor: destructive ? scheme.error : surfaces.primaryCta,
              foregroundColor: destructive
                  ? scheme.onError
                  : surfaces.onPrimaryCta,
              isTelevision: isTelevision,
              expand: expandButtons,
              onPressed: onConfirm,
            );
            if (stackVertically) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  confirmButton,
                  const SizedBox(height: LumaSpacing.xs),
                  cancelButton,
                ],
              );
            }
            if (isDialog) {
              return Wrap(
                alignment: WrapAlignment.end,
                spacing: LumaSpacing.sm,
                runSpacing: LumaSpacing.xs,
                children: [cancelButton, confirmButton],
              );
            }
            return Row(
              children: [
                Expanded(child: cancelButton),
                const SizedBox(width: LumaSpacing.sm),
                Expanded(child: confirmButton),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// 确认弹层内部使用的胶囊按钮，视觉高度 44dp（TV 56dp），触控区补足至 48dp。
class _LumaSheetPillButton extends StatefulWidget {
  const _LumaSheetPillButton({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.isTelevision,
    required this.onPressed,
    this.autofocus = false,
    this.expand = false,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool isTelevision;
  final VoidCallback onPressed;
  final bool autofocus;
  final bool expand;

  @override
  State<_LumaSheetPillButton> createState() => _LumaSheetPillButtonState();
}

class _LumaSheetPillButtonState extends State<_LumaSheetPillButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final visualHeight = widget.isTelevision
        ? LumaTvLayout.controlMinHeight
        : LumaLayout.buttonHeight;
    final radius = BorderRadius.circular(LumaRadii.pill);
    final overlay = _pressed
        ? widget.foregroundColor.withValues(alpha: LumaOpacity.pressed)
        : _hovered
        ? widget.foregroundColor.withValues(alpha: LumaOpacity.hover)
        : Colors.transparent;
    final focusStroke = widget.isTelevision ? LumaTvLayout.focusStroke : 2.0;

    return Semantics(
      button: true,
      label: widget.label,
      child: FocusableActionDetector(
        autofocus: widget.autofocus,
        mouseCursor: SystemMouseCursors.click,
        onFocusChange: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: widget.isTelevision
                  ? LumaTvLayout.controlMinHeight
                  : LumaLayout.minTapTarget,
            ),
            child: Center(
              heightFactor: 1,
              widthFactor: widget.expand ? null : 1,
              child: AnimatedContainer(
                duration: LumaMotion.forContext(context, LumaMotion.fast),
                curve: LumaMotion.standard,
                width: widget.expand ? double.infinity : null,
                constraints: BoxConstraints(
                  minHeight: visualHeight,
                  minWidth: 92,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: LumaSpacing.lg,
                  vertical: LumaSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(overlay, widget.backgroundColor),
                  borderRadius: radius,
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: _focused
                      ? Border.all(color: surfaces.accent, width: focusStroke)
                      : null,
                ),
                child: Center(
                  widthFactor: widget.expand ? null : 1,
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: widget.foregroundColor,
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
