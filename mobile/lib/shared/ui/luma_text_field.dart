// 轻影自研输入框：采用顶部外置标签、sunken 凹槽填充、静止零描边与聚焦琥珀描边，
// 替代 Material 默认浮标线框。与 LumaSurfaces、LumaRadii、LumaStroke 协作，
// 未传入 focusNode 或 controller 时由本组件自行托管并在销毁时释放。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// 轻影通用单行/多行文本输入框，支持外置标签、密码显隐切换与胶囊搜索态。
///
/// 视觉上使用 [LumaSurfaces.sunken] 凹槽填充与静止零描边，聚焦时绘制 1.5px
/// [LumaSurfaces.accent] 描边，报错时切换为 1.5px 错误色描边。
/// 容器以 [height] 为最小高度，在大字号缩放或多行输入时自动增高而不裁切文字。
class LumaTextField extends StatefulWidget {
  /// 创建一个轻影输入框。
  ///
  /// [showPasswordToggle] 为 true 时自动在右侧提供 48dp 可点击密码显隐切换按钮；
  /// [pill] 为 true 时改用全圆角胶囊形态（常用于搜索栏）。
  const LumaTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffix,
    this.obscureText = false,
    this.showPasswordToggle = false,
    this.pill = false,
    this.enabled = true,
    this.autofocus = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.autofillHints,
    this.maxLength,
    this.minLines,
    this.maxLines = 1,
    this.onChanged,
    this.onSubmitted,
    this.height = LumaLayout.inputHeight,
  });

  /// 外部文本控制器；为空时由组件内部创建并托管生命周期。
  final TextEditingController? controller;

  /// 外部焦点节点；为空时由组件内部创建以驱动聚焦描边。
  final FocusNode? focusNode;

  /// 输入框上方 6dp 处展示的清晰小标题；为 null 时不渲染顶部标签。
  final String? label;

  /// 输入为空时显示的占位提示文案。
  final String? hintText;

  /// 输入框下方的辅助说明；存在 [errorText] 时优先展示错误文案。
  final String? helperText;

  /// 输入框下方的错误提示，非空时同时将容器切换为错误色描边。
  final String? errorText;

  /// 左侧前置图标，自动按可用态与主题表面着色。
  final IconData? prefixIcon;

  /// 右侧自定义附加控件（如清空按钮或状态指示）。
  final Widget? suffix;

  /// 是否初始隐藏输入明文（密码输入）。
  final bool obscureText;

  /// 是否在右侧自动提供 48dp 可点击密码显隐切换按钮。
  final bool showPasswordToggle;

  /// 是否使用胶囊圆角（[LumaRadii.pill]）；默认使用 [LumaRadii.large]。
  final bool pill;

  /// 是否允许编辑与交互；为 false 时使用禁用弱对比色且屏蔽聚焦描边。
  final bool enabled;

  /// 挂载后是否自动请求输入焦点。
  final bool autofocus;

  /// 是否启用系统拼写自动纠错。
  final bool autocorrect;

  /// 是否启用输入法联想建议。
  final bool enableSuggestions;

  /// 软键盘输入类型。
  final TextInputType? keyboardType;

  /// 软键盘主动作按钮类型（如 Next / Done / Search）。
  final TextInputAction? textInputAction;

  /// 文本格式化或输入过滤规则。
  final List<TextInputFormatter>? inputFormatters;

  /// 系统自动填充语义提示。
  final Iterable<String>? autofillHints;

  /// 最大字符数限制；设置后将在底栏右侧显示当前字数计数。
  final int? maxLength;

  /// 多行输入时的最小可见行数。
  final int? minLines;

  /// 最大可见行数；默认单行（1），传 null 表示随内容自动扩展。
  final int? maxLines;

  /// 文本变化时触发的回调。
  final ValueChanged<String>? onChanged;

  /// 用户按下键盘提交动作时触发的回调。
  final ValueChanged<String>? onSubmitted;

  /// 输入容器最小高度，默认 52dp；字号放大或多行场景会自动撑高。
  final double height;

  @override
  State<LumaTextField> createState() => _LumaTextFieldState();
}

class _LumaTextFieldState extends State<LumaTextField> {
  TextEditingController? _ownedController;
  FocusNode? _ownedFocusNode;
  late bool _obscured;
  bool _focused = false;

  TextEditingController get _effectiveController =>
      widget.controller ?? (_ownedController ??= TextEditingController());

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _obscured = widget.obscureText;
    _attachFocusListener(_effectiveFocusNode);
    if (widget.maxLength != null) {
      _effectiveController.addListener(_handleCounterChanged);
    }
  }

  @override
  void didUpdateWidget(LumaTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.obscureText != widget.obscureText) {
      _obscured = widget.obscureText;
    }
    if (oldWidget.focusNode != widget.focusNode) {
      final oldNode = oldWidget.focusNode ?? _ownedFocusNode;
      oldNode?.removeListener(_handleFocusChanged);
      if (widget.focusNode != null && _ownedFocusNode != null) {
        _ownedFocusNode!.dispose();
        _ownedFocusNode = null;
      }
      _attachFocusListener(_effectiveFocusNode);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.maxLength != widget.maxLength) {
      final oldController = oldWidget.controller ?? _ownedController;
      if (oldWidget.maxLength != null) {
        oldController?.removeListener(_handleCounterChanged);
      }
      if (widget.controller != null && _ownedController != null) {
        _ownedController!.dispose();
        _ownedController = null;
      }
      if (widget.maxLength != null) {
        _effectiveController.addListener(_handleCounterChanged);
      }
    }
  }

  void _attachFocusListener(FocusNode node) {
    _focused = node.hasFocus;
    node.addListener(_handleFocusChanged);
  }

  void _handleFocusChanged() {
    final next = _effectiveFocusNode.hasFocus;
    if (next != _focused && mounted) {
      setState(() => _focused = next);
    }
  }

  void _handleCounterChanged() {
    if (mounted) setState(() {});
  }

  void _toggleObscured() {
    if (!widget.enabled) return;
    setState(() => _obscured = !_obscured);
  }

  void _focusField() {
    if (!widget.enabled) return;
    if (!_effectiveFocusNode.hasFocus) {
      _effectiveFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    final node = widget.focusNode ?? _ownedFocusNode;
    node?.removeListener(_handleFocusChanged);
    _ownedFocusNode?.dispose();
    final controller = widget.controller ?? _ownedController;
    if (widget.maxLength != null) {
      controller?.removeListener(_handleCounterChanged);
    }
    _ownedController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = context.lumaSurfaces;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final isFocused = widget.enabled && _focused;
    final borderRadius = BorderRadius.circular(
      widget.pill ? LumaRadii.pill : LumaRadii.large,
    );
    final effectiveMaxLines = _obscured
        ? 1
        : (widget.minLines != null &&
                  widget.maxLines != null &&
                  widget.maxLines! < widget.minLines!
              ? widget.minLines
              : widget.maxLines);
    final effectiveMinLines = _obscured ? null : widget.minLines;
    final isMultiline =
        (effectiveMaxLines == null || effectiveMaxLines > 1) ||
        (effectiveMinLines != null && effectiveMinLines > 1);

    final Border? activeBorder = hasError
        ? Border.all(color: scheme.error, width: LumaStroke.focused)
        : isFocused
        ? Border.all(color: surfaces.accent, width: LumaStroke.focused)
        : null;

    final hasTrailing = widget.showPasswordToggle || widget.suffix != null;
    final leftPadding = widget.prefixIcon != null
        ? (widget.pill ? LumaSpacing.md : LumaSpacing.sm + 2)
        : (widget.pill ? LumaSpacing.md + 4 : LumaSpacing.md);
    final rightPadding = hasTrailing
        ? LumaSpacing.xxs
        : (widget.pill ? LumaSpacing.md + 4 : LumaSpacing.md);
    final verticalPadding = widget.height < LumaLayout.minTapTarget
        ? LumaSpacing.xs
        : LumaSpacing.sm;

    final textStyle = theme.textTheme.bodyLarge?.copyWith(
      color: widget.enabled ? surfaces.ink : surfaces.faint,
    );
    final hintStyle = theme.textTheme.bodyLarge?.copyWith(
      color: surfaces.faint,
    );
    final iconColor = !widget.enabled
        ? surfaces.faint
        : hasError
        ? scheme.error
        : isFocused
        ? surfaces.ink
        : surfaces.muted;

    final trailingWidgets = <Widget>[
      if (widget.suffix != null) widget.suffix!,
      if (widget.showPasswordToggle)
        _PasswordVisibilityToggle(
          obscured: _obscured,
          enabled: widget.enabled,
          onToggle: _toggleObscured,
        ),
    ];

    final fieldBox = MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.text
          : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? _focusField : null,
        child: AnimatedContainer(
          key: const ValueKey('luma-text-field-box'),
          duration: LumaMotion.forContext(context, LumaMotion.fast),
          curve: LumaMotion.standard,
          constraints: BoxConstraints(minHeight: widget.height),
          decoration: BoxDecoration(
            color: surfaces.sunken,
            borderRadius: borderRadius,
          ),
          // 描边画在前景层，聚焦/报错切换不改变内层约束与基线位置。
          foregroundDecoration: BoxDecoration(
            borderRadius: borderRadius,
            border: activeBorder,
          ),
          padding: EdgeInsets.only(left: leftPadding, right: rightPadding),
          child: Row(
            crossAxisAlignment: isMultiline
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (widget.prefixIcon != null) ...[
                Padding(
                  padding: EdgeInsets.only(
                    top: isMultiline ? verticalPadding + 2 : 0,
                  ),
                  child: Icon(
                    widget.prefixIcon,
                    size: LumaIconSize.compact,
                    color: iconColor,
                  ),
                ),
                const SizedBox(width: LumaSpacing.sm - 2),
              ],
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: verticalPadding),
                  // 清空外层 Material InputDecorationTheme，避免叠画边框与额外高度约束。
                  child: Theme(
                    data: theme.copyWith(
                      inputDecorationTheme: const InputDecorationTheme(),
                    ),
                    child: TextField(
                      controller: _effectiveController,
                      focusNode: _effectiveFocusNode,
                      enabled: widget.enabled,
                      autofocus: widget.autofocus,
                      autocorrect: widget.autocorrect,
                      enableSuggestions: widget.enableSuggestions,
                      obscureText: _obscured,
                      keyboardType: widget.keyboardType,
                      textInputAction: widget.textInputAction,
                      inputFormatters: widget.inputFormatters,
                      autofillHints: widget.autofillHints,
                      maxLength: widget.maxLength,
                      minLines: effectiveMinLines,
                      maxLines: effectiveMaxLines,
                      onChanged: widget.onChanged,
                      onSubmitted: widget.onSubmitted,
                      style: textStyle,
                      cursorColor: surfaces.accent,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        isDense: true,
                        filled: false,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                        counterText: '',
                        hintText: widget.hintText,
                        hintStyle: hintStyle,
                      ),
                    ),
                  ),
                ),
              ),
              if (trailingWidgets.isNotEmpty) ...[
                const SizedBox(width: LumaSpacing.xxs),
                Padding(
                  padding: EdgeInsets.only(top: isMultiline ? 4 : 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: trailingWidgets,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final bottomText = hasError ? widget.errorText : widget.helperText;
    final showBottomRow =
        (bottomText != null && bottomText.isNotEmpty) ||
        widget.maxLength != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.label != null && widget.label!.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Text(
              widget.label!,
              style: theme.textTheme.labelLarge?.copyWith(
                color: !widget.enabled
                    ? surfaces.faint
                    : hasError
                    ? scheme.error
                    : isFocused
                    ? surfaces.ink
                    : surfaces.muted,
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        fieldBox,
        if (showBottomRow) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (bottomText != null && bottomText.isNotEmpty)
                  Expanded(
                    child: Semantics(
                      liveRegion: hasError,
                      child: Text(
                        bottomText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: hasError ? scheme.error : surfaces.muted,
                        ),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (widget.maxLength != null) ...[
                  const SizedBox(width: LumaSpacing.xs),
                  Text(
                    '${_effectiveController.text.characters.length}/${widget.maxLength}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: surfaces.faint,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// 输入框右侧 48dp 触控区的密码显隐切换钮，不依赖 Material IconButton。
class _PasswordVisibilityToggle extends StatefulWidget {
  const _PasswordVisibilityToggle({
    required this.obscured,
    required this.enabled,
    required this.onToggle,
  });

  final bool obscured;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  State<_PasswordVisibilityToggle> createState() =>
      _PasswordVisibilityToggleState();
}

class _PasswordVisibilityToggleState extends State<_PasswordVisibilityToggle> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final tooltip = widget.obscured ? '显示密码' : '隐藏密码';
    final fillColor = !widget.enabled
        ? Colors.transparent
        : _pressed
        ? surfaces.ink.withValues(alpha: LumaOpacity.pressed)
        : _hovered
        ? surfaces.ink.withValues(alpha: LumaOpacity.hover)
        : Colors.transparent;

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        label: tooltip,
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
                if (widget.enabled) widget.onToggle();
                return null;
              },
            ),
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) {
                if (widget.enabled) widget.onToggle();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? widget.onToggle : null,
            onTapDown: widget.enabled
                ? (_) => setState(() => _pressed = true)
                : null,
            onTapUp: widget.enabled
                ? (_) => setState(() => _pressed = false)
                : null,
            onTapCancel: widget.enabled
                ? () => setState(() => _pressed = false)
                : null,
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
                    border: _focused && widget.enabled
                        ? Border.all(color: surfaces.accent, width: 2)
                        : null,
                  ),
                  child: Icon(
                    widget.obscured
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: LumaIconSize.compact,
                    color: widget.enabled ? surfaces.muted : surfaces.faint,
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
