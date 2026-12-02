// 手机底栏与宽屏侧栏共用的导航项与滑动胶囊组件。
// 胶囊几何由外层栏计算并传入，导航项只负责同一位置的悬停、按压、焦点反馈。
// 选中态与胶囊动画随分支切换在首帧立即同步更新。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../app_destination.dart';

/// 导航项内容排布：底栏与收起侧栏为图标在上，展开侧栏为图标与文字同行。
enum NavigationItemLayout { stacked, inline }

/// 按槽位进度 [t] 在相邻胶囊矩形之间分段插值，跨多个槽位时依次经过中间项。
///
/// 进度来自选中动画，矩形来自当前布局；窗口缩放时胶囊立即贴合新布局。
Rect lerpNavigationSlots(List<Rect> rects, double t) {
  final clamped = t.clamp(0.0, rects.length - 1.0);
  final lower = clamped.floor();
  final upper = clamped.ceil();
  return Rect.lerp(rects[lower], rects[upper], clamped - lower)!;
}

/// 选中项背后的中性滑动胶囊；外层栏通过合成层平移驱动位移，自身隔离重绘边界。
///
/// 遵循「选中靠高度，进行中靠颜色」：宽屏侧栏（[elevated] 为 true）在浅色下以
/// `surfaces.raised` 轻浮起承托选中态；窄屏底栏在浅色下使用 `surfaces.sunken` 中性胶囊；
/// 深色统一使用极淡中性亮底，不借用晨光强调色。
class NavigationCapsule extends StatelessWidget {
  /// 创建导航选中胶囊；宽屏侧栏传 [elevated] 为 true。
  const NavigationCapsule({super.key, this.elevated = false});

  /// 是否在浅色模式下采用抬升白底配轻阴影（用于宽屏侧栏 `railCanvas` 底布）。
  final bool elevated;

  /// 解析当前亮度与布局语义下胶囊使用的背景色，供组件与测试共用。
  static Color resolveColor(LumaSurfaces surfaces, {bool elevated = false}) {
    if (surfaces.isDark) {
      return surfaces.ink.withValues(alpha: 0.10);
    }
    return elevated ? surfaces.raised : surfaces.sunken;
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final useElevatedLight = elevated && !surfaces.isDark;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: resolveColor(surfaces, elevated: elevated),
          borderRadius: BorderRadius.circular(LumaRadii.badge),
          boxShadow: useElevatedLight ? elevation.card : const [],
        ),
      ),
    );
  }
}

/// 单个导航项：整块区域可点击，反馈只画在 [capsule] 所在的胶囊里。
///
/// [capsule] 是相对导航项左上角的矩形，必须与外层滑动胶囊的落点一致。
/// 支持触控、鼠标悬停、键盘焦点与 Enter/Space 激活；不产生水波纹。
class NavigationItem extends StatefulWidget {
  const NavigationItem({
    super.key,
    required this.destination,
    required this.layout,
    required this.capsule,
    required this.selected,
    bool? semanticallySelected,
    required this.onTap,
    this.semanticsKey,
  }) : semanticallySelected = semanticallySelected ?? selected;

  final AppDestination destination;
  final NavigationItemLayout layout;
  final Rect capsule;

  /// 视觉选中状态：决定图标、颜色与字重，随分支切换立即更新。
  final bool selected;

  /// 语义选中状态：供读屏与测试读取，默认与 [selected] 一致。
  final bool semanticallySelected;
  final VoidCallback onTap;

  /// 挂在语义节点上的 key，供壳层测试定位导航项。
  final Key? semanticsKey;

  @override
  State<NavigationItem> createState() => _NavigationItemState();
}

class _NavigationItemState extends State<NavigationItem> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final destination = widget.destination;
    final selected = widget.selected;
    final contentColor = selected ? surfaces.ink : surfaces.muted;
    final overlayOpacity = _pressed
        ? LumaOpacity.pressed
        : _hovered
        ? LumaOpacity.hover
        : 0.0;
    // 只有键盘导航时才画焦点描边，触控点击不留残影。
    final showFocusRing =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final baseStyle = widget.layout == NavigationItemLayout.stacked
        ? theme.textTheme.labelMedium
        : theme.textTheme.labelLarge;
    final labelStyle = baseStyle?.copyWith(
      color: contentColor,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      height: 1.3,
    );
    final icon = Icon(
      selected ? destination.selectedIcon : destination.icon,
      color: contentColor,
      size: LumaIconSize.action,
    );
    final label = Text(
      destination.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: labelStyle,
    );
    final capsule = widget.capsule;

    return Semantics(
      key: widget.semanticsKey,
      button: true,
      selected: widget.semanticallySelected,
      label: destination.label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onHover: (value) => setState(() => _hovered = value),
          onHighlightChanged: (value) => setState(() => _pressed = value),
          onFocusChange: (value) => setState(() => _focused = value),
          mouseCursor: SystemMouseCursors.click,
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: capsule,
                child: AnimatedContainer(
                  duration: LumaMotion.forContext(context, LumaMotion.fast),
                  curve: LumaMotion.standard,
                  decoration: ShapeDecoration(
                    color: contentColor.withValues(alpha: overlayOpacity),
                    shape: StadiumBorder(
                      side: showFocusRing
                          ? BorderSide(color: surfaces.accent, width: 2)
                          : BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (widget.layout == NavigationItemLayout.stacked) ...[
                Positioned.fromRect(
                  rect: capsule,
                  child: Center(child: icon),
                ),
                Positioned(
                  left: LumaSpacing.xxs,
                  right: LumaSpacing.xxs,
                  top: capsule.bottom + LumaSpacing.xxs,
                  child: Center(child: label),
                ),
              ] else
                Positioned.fromRect(
                  rect: capsule,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumaSpacing.md,
                    ),
                    child: Row(
                      children: [
                        icon,
                        const SizedBox(width: LumaSpacing.sm),
                        Expanded(child: label),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
