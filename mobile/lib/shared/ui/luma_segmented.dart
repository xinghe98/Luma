// 轻影自研凹槽分段切换控件，遵循「选中靠高度」原则，以浮起滑块标识当前选项。
// 协同 LumaSurfaces、LumaElevation 与 LumaMotion 驱动 150ms 平滑位移；
// 滑动期间不绘制阴影，落定后以透明层淡入缓存的轻柔阴影以避免每帧重算模糊。
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/theme.dart';

/// [LumaSegmented] 的单个互斥选项描述。
@immutable
class LumaSegmentOption<T> {
  /// 创建分段选项。
  const LumaSegmentOption({
    required this.value,
    required this.label,
    this.icon,
  });

  /// 选项对应的唯一业务值。
  final T value;

  /// 展示文案。
  final String label;

  /// 可选前置图标。
  final IconData? icon;
}

/// 轻影凹槽分段控件，外层为 36dp 视觉高（10dp 圆角）的 `surfaces.sunken` 轨道，
/// 内缩 3dp 后承载 30dp 视觉高（7dp 同心圆角）的 `surfaces.raised` 浮起选中滑块。
///
/// [expanded] 为 true 时各选项等宽撑满可用宽度；为 false 时紧凑自适应宽并在窄屏或
/// 大字体缩放下支持横向滚动，每个选项均具备独立无障碍语义、键盘激活与 ≥ 48dp 触控高。
class LumaSegmented<T> extends StatefulWidget {
  /// 创建凹槽分段切换控件。
  const LumaSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.expanded = false,
    this.focusBorderWidth = 2,
  });

  /// 有序互斥选项列表。
  final List<LumaSegmentOption<T>> options;

  /// 当前选中的值。
  final T value;

  /// 选项变化回调；为 null 时整体进入禁用态。
  final ValueChanged<T>? onChanged;

  /// 为 true 时各选项等宽铺满容器；为 false 时紧凑排布并支持横向滚动。
  final bool expanded;

  /// 键盘焦点环线宽；普通端默认 2dp，TV 端可传 3dp。
  final double focusBorderWidth;

  @override
  State<LumaSegmented<T>> createState() => _LumaSegmentedState<T>();
}

class _LumaSegmentedState<T> extends State<LumaSegmented<T>>
    with TickerProviderStateMixin {
  static const double _trackPadding = 3.0;
  static const double _verticalTapInset =
      (LumaLayout.minTapTarget - LumaLayout.buttonHeight) / 2;

  late final AnimationController _slideController;
  late final Animation<double> _slideCurve;
  late final AnimationController _shadowController;

  final GlobalKey _trackKey = GlobalKey();
  List<GlobalKey> _itemKeys = [];
  List<_SegmentSpan> _spans = const [];

  bool _isSliding = false;
  double _fromAlignX = 0;
  double _toAlignX = 0;
  _SegmentSpan? _fromSpan;
  _SegmentSpan? _toSpan;
  bool _measureScheduled = false;

  int get _selectedIndex =>
      widget.options.indexWhere((option) => option.value == widget.value);

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: LumaMotion.fast,
      value: 1,
    );
    _slideCurve = CurvedAnimation(
      parent: _slideController,
      curve: LumaMotion.standard,
    );
    _slideController.addStatusListener(_handleSlideStatus);

    _shadowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      value: 1,
    );

    _syncItemKeys();
    final initialIndex = _selectedIndex;
    if (initialIndex >= 0) {
      final align = _alignmentFor(initialIndex, widget.options.length);
      _fromAlignX = align;
      _toAlignX = align;
    }
    if (!widget.expanded) {
      _scheduleMeasure();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.expanded) {
      _scheduleMeasure();
    }
  }

  @override
  void didUpdateWidget(LumaSegmented<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final optionsChanged =
        oldWidget.options.length != widget.options.length ||
        oldWidget.expanded != widget.expanded;
    if (optionsChanged) {
      _syncItemKeys();
    }

    final oldIndex = oldWidget.options.indexWhere(
      (option) => option.value == oldWidget.value,
    );
    final newIndex = _selectedIndex;

    if (!widget.expanded && optionsChanged) {
      _spans = const [];
      _scheduleMeasure();
    }

    if (newIndex < 0) {
      _isSliding = false;
      return;
    }

    final targetAlign = _alignmentFor(newIndex, widget.options.length);
    if (oldWidget.value != widget.value &&
        oldIndex >= 0 &&
        oldIndex != newIndex &&
        !optionsChanged) {
      final duration = LumaMotion.forContext(context, LumaMotion.fast);
      if (duration == Duration.zero) {
        _fromAlignX = targetAlign;
        _toAlignX = targetAlign;
        if (!widget.expanded && _measureNow() && newIndex < _spans.length) {
          _fromSpan = _spans[newIndex];
          _toSpan = _spans[newIndex];
        }
        _slideController.value = 1;
        _shadowController.value = 1;
        _isSliding = false;
      } else {
        _fromAlignX = _currentAlignX();
        _toAlignX = targetAlign;
        if (!widget.expanded && _measureNow() && newIndex < _spans.length) {
          _fromSpan =
              _currentSpan() ??
              (oldIndex < _spans.length ? _spans[oldIndex] : _spans[newIndex]);
          _toSpan = _spans[newIndex];
        }
        _isSliding = true;
        // 移动开始立即撤掉阴影，待落定后再平滑淡入。
        _shadowController.value = 0;
        _slideController.duration = duration;
        _slideController.forward(from: 0);
      }
    } else if (optionsChanged || oldIndex < 0) {
      _fromAlignX = targetAlign;
      _toAlignX = targetAlign;
      _slideController.value = 1;
      _shadowController.value = 1;
      _isSliding = false;
      if (!widget.expanded) {
        _scheduleMeasure();
      }
    }
  }

  @override
  void dispose() {
    _slideController.removeStatusListener(_handleSlideStatus);
    _slideController.dispose();
    _shadowController.dispose();
    super.dispose();
  }

  void _syncItemKeys() {
    _itemKeys = List<GlobalKey>.generate(
      widget.options.length,
      (_) => GlobalKey(),
    );
  }

  void _handleSlideStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _isSliding) {
      setState(() => _isSliding = false);
      final fadeDuration = LumaMotion.forContext(
        context,
        const Duration(milliseconds: 120),
      );
      if (fadeDuration == Duration.zero) {
        _shadowController.value = 1;
      } else {
        _shadowController.duration = fadeDuration;
        _shadowController.forward(from: 0);
      }
    }
  }

  double _alignmentFor(int index, int count) {
    if (count <= 1) return 0;
    return -1.0 + 2.0 * index / (count - 1);
  }

  double _currentAlignX() =>
      lerpDouble(_fromAlignX, _toAlignX, _slideCurve.value) ?? _toAlignX;

  _SegmentSpan? _currentSpan() {
    if (_fromSpan == null || _toSpan == null) {
      final index = _selectedIndex;
      return index >= 0 && index < _spans.length ? _spans[index] : null;
    }
    return _SegmentSpan(
      left: lerpDouble(_fromSpan!.left, _toSpan!.left, _slideCurve.value)!,
      width: lerpDouble(_fromSpan!.width, _toSpan!.width, _slideCurve.value)!,
    );
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted || widget.expanded) return;
      if (_measureNow()) {
        final index = _selectedIndex;
        if (!_isSliding && index >= 0 && index < _spans.length) {
          _fromSpan = _spans[index];
          _toSpan = _spans[index];
        }
        setState(() {});
      }
    });
  }

  /// 同步测量紧凑模式下每个选项相对轨道内层的水平偏移与宽度。
  bool _measureNow() {
    final trackBox = _trackKey.currentContext?.findRenderObject() as RenderBox?;
    if (trackBox == null || !trackBox.hasSize) return false;

    final next = <_SegmentSpan>[];
    for (final key in _itemKeys) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return false;
      final transform = box.getTransformTo(trackBox);
      final origin = MatrixUtils.transformPoint(transform, Offset.zero);
      next.add(_SegmentSpan(left: origin.dx, width: box.size.width));
    }

    if (next.length == _spans.length) {
      var identical = true;
      for (var i = 0; i < next.length; i++) {
        if ((next[i].left - _spans[i].left).abs() > 0.25 ||
            (next[i].width - _spans[i].width).abs() > 0.25) {
          identical = false;
          break;
        }
      }
      if (identical) return true;
    }

    _spans = next;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.isEmpty) {
      return const SizedBox.shrink();
    }

    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final trackRadius = BorderRadius.circular(LumaRadii.control);
    final thumbRadius = BorderRadius.circular(LumaRadii.controlSmall - 1);
    final selectedIndex = _selectedIndex;
    final useMeasuredThumb = !widget.expanded && _spans.length == widget.options.length;
    final fallbackStaticThumb = !widget.expanded && !useMeasuredThumb;

    final segments = <Widget>[
      for (var i = 0; i < widget.options.length; i++)
        _buildSegmentItem(
          index: i,
          option: widget.options[i],
          selected: i == selectedIndex,
          renderStaticThumb: fallbackStaticThumb && i == selectedIndex,
          surfaces: surfaces,
          elevation: elevation,
        ),
    ];

    Widget trackContent = Stack(
      key: _trackKey,
      alignment: Alignment.centerLeft,
      children: [
        if (selectedIndex >= 0 && (widget.expanded || useMeasuredThumb))
          Positioned.fill(
            child: IgnorePointer(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: _verticalTapInset + _trackPadding,
                ),
                child: AnimatedBuilder(
                  animation: _slideCurve,
                  builder: (context, child) {
                    if (widget.expanded) {
                      return Align(
                        alignment: AlignmentDirectional(_currentAlignX(), 0),
                        child: FractionallySizedBox(
                          widthFactor: 1 / widget.options.length,
                          heightFactor: 1,
                          child: child,
                        ),
                      );
                    }
                    final span = _currentSpan();
                    if (span == null) return const SizedBox.shrink();
                    return Stack(
                      children: [
                        Positioned(
                          left: span.left,
                          top: 0,
                          bottom: 0,
                          width: span.width,
                          child: child!,
                        ),
                      ],
                    );
                  },
                  child: _buildThumbVisual(
                    surfaces: surfaces,
                    elevation: elevation,
                    thumbRadius: thumbRadius,
                  ),
                ),
              ),
            ),
          ),
        Row(
          mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
          children: segments,
        ),
      ],
    );

    if (!widget.expanded) {
      trackContent = _ResizeObserver(
        onResize: _scheduleMeasure,
        child: trackContent,
      );
    }

    // 外层轨道视觉高度按 36dp（与默认图标按钮及 M 号按钮一致）落在 ≥ 48dp 触控区内，
    // 滑块内缩 3dp 后为 30dp（7dp 同心圆角），与同行筛选标签视觉齐平。
    final track = Stack(
      alignment: Alignment.centerLeft,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: _verticalTapInset,
          bottom: _verticalTapInset,
          child: IgnorePointer(
            child: DecoratedBox(
              key: const ValueKey('luma-segmented-track'),
              decoration: BoxDecoration(
                color: surfaces.sunken,
                borderRadius: trackRadius,
                border: Border.all(
                  color: surfaces.hairline,
                  width: LumaStroke.hairline,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _trackPadding),
          child: trackContent,
        ),
      ],
    );

    if (widget.expanded) {
      return track;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: track,
    );
  }

  /// 构建浮起滑块外观：滑动期间不画阴影，落定后由透明层淡入缓存阴影。
  Widget _buildThumbVisual({
    required LumaSurfaces surfaces,
    required LumaElevation elevation,
    required BorderRadius thumbRadius,
  }) {
    final thumbFill = DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.raised,
        borderRadius: thumbRadius,
        border: Border.all(
          color: surfaces.controlBorder,
          width: LumaStroke.hairline,
        ),
      ),
    );

    if (_isSliding || elevation.control.isEmpty) {
      return thumbFill;
    }

    return Stack(
      fit: StackFit.passthrough,
      children: [
        FadeTransition(
          opacity: _shadowController,
          child: RepaintBoundary(
            child: DecoratedBox(
              key: const ValueKey('luma-segmented-settled-shadow'),
              decoration: BoxDecoration(
                borderRadius: thumbRadius,
                boxShadow: elevation.control,
              ),
            ),
          ),
        ),
        thumbFill,
      ],
    );
  }

  Widget _buildSegmentItem({
    required int index,
    required LumaSegmentOption<T> option,
    required bool selected,
    required bool renderStaticThumb,
    required LumaSurfaces surfaces,
    required LumaElevation elevation,
  }) {
    final item = _LumaSegmentCell(
      key: _itemKeys[index],
      label: option.label,
      icon: option.icon,
      selected: selected,
      enabled: widget.onChanged != null,
      expanded: widget.expanded,
      renderStaticThumb: renderStaticThumb,
      thumbVerticalInset: _verticalTapInset + _trackPadding,
      focusBorderWidth: widget.focusBorderWidth,
      onActivate: () => widget.onChanged?.call(option.value),
    );

    return widget.expanded ? Expanded(child: item) : item;
  }
}

class _LumaSegmentCell extends StatefulWidget {
  const _LumaSegmentCell({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.expanded,
    required this.renderStaticThumb,
    required this.thumbVerticalInset,
    required this.focusBorderWidth,
    required this.onActivate,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final bool expanded;
  final bool renderStaticThumb;
  final double thumbVerticalInset;
  final double focusBorderWidth;
  final VoidCallback onActivate;

  @override
  State<_LumaSegmentCell> createState() => _LumaSegmentCellState();
}

class _LumaSegmentCellState extends State<_LumaSegmentCell> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(_LumaSegmentCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && (_hovered || _pressed)) {
      _hovered = false;
      _pressed = false;
    }
  }

  void _handleActivate() {
    if (widget.enabled) {
      widget.onActivate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final thumbRadius = BorderRadius.circular(LumaRadii.controlSmall - 1);

    final fg = !widget.enabled
        ? surfaces.faint
        : widget.selected || _hovered
        ? surfaces.ink
        : surfaces.muted;

    final interactionFill = !widget.enabled || widget.selected
        ? null
        : _pressed
        ? surfaces.ink.withValues(alpha: LumaOpacity.pressed)
        : _hovered
        ? surfaces.ink.withValues(alpha: LumaOpacity.hover)
        : null;

    final textStyle =
        (theme.textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
          color: fg,
          fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
        );

    final staticDecoration = widget.renderStaticThumb
        ? BoxDecoration(
            color: surfaces.raised,
            borderRadius: thumbRadius,
            border: Border.all(
              color: surfaces.controlBorder,
              width: LumaStroke.hairline,
            ),
            boxShadow: elevation.control,
          )
        : interactionFill != null
        ? BoxDecoration(color: interactionFill, borderRadius: thumbRadius)
        : null;

    return Semantics(
      container: true,
      button: true,
      enabled: widget.enabled,
      selected: widget.selected,
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _handleActivate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _handleActivate();
              return null;
            },
          ),
        },
        child: Focus(
          canRequestFocus: widget.enabled,
          skipTraversal: !widget.enabled,
          descendantsAreFocusable: false,
          onFocusChange: (value) {
            if (_focused != value) {
              setState(() => _focused = value);
            }
          },
          child: MouseRegion(
            cursor: widget.enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (_) {
              if (widget.enabled && !_hovered) {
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
              onTapDown: widget.enabled
                  ? (_) {
                      if (!_pressed) setState(() => _pressed = true);
                    }
                  : null,
              onTapUp: widget.enabled
                  ? (_) {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTapCancel: widget.enabled
                  ? () {
                      if (_pressed) setState(() => _pressed = false);
                    }
                  : null,
              onTap: widget.enabled ? _handleActivate : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: LumaLayout.minTapTarget,
                  minHeight: LumaLayout.minTapTarget,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: widget.thumbVerticalInset,
                  ),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: _focused
                        ? BoxDecoration(
                            borderRadius: thumbRadius,
                            border: Border.all(
                              color: surfaces.accent,
                              width: widget.focusBorderWidth,
                            ),
                          )
                        : const BoxDecoration(),
                    child: DecoratedBox(
                      decoration: staticDecoration ?? const BoxDecoration(),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.expanded ? LumaSpacing.xs : 12,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: widget.expanded
                              ? MainAxisSize.max
                              : MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (widget.icon != null) ...[
                              Icon(widget.icon, size: 15, color: fg),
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

@immutable
class _SegmentSpan {
  const _SegmentSpan({required this.left, required this.width});

  final double left;
  final double width;
}

/// 监听紧凑分段轨道尺寸变化，确保字号缩放或窗口变更后滑块位置保持对齐。
class _ResizeObserver extends SingleChildRenderObjectWidget {
  const _ResizeObserver({required this.onResize, super.child});

  final VoidCallback onResize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderResizeObserver(onResize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderResizeObserver renderObject,
  ) {
    renderObject.onResize = onResize;
  }
}

class _RenderResizeObserver extends RenderProxyBox {
  _RenderResizeObserver(this.onResize);

  VoidCallback onResize;
  Size? _lastSize;

  @override
  void performLayout() {
    super.performLayout();
    if (_lastSize != size) {
      _lastSize = size;
      onResize();
    }
  }
}
