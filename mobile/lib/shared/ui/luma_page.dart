// 轻影页面统一骨架与响应式边距度量，基于 LayoutBuilder 局部约束计算居中限宽。
// 与 LumaTopBar / LumaSliverTopBar 通过 LumaPageScope 共享宽度档位，避免双层留白。
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// 页面最大内容宽度语义档位，对应 [LumaLayout] 中既定断点。
enum LumaPageWidth {
  /// 标准浏览页（首页、媒体库、搜索与合集），最大宽度 1280dp。
  standard(LumaLayout.contentMaxWidth),

  /// 作品详情与宽屏双栏页，最大宽度 1160dp。
  detail(LumaLayout.detailMaxWidth),

  /// 设置与单栏表单页，最大宽度 720dp。
  compact(LumaLayout.settingsMaxWidth);

  const LumaPageWidth(this.maxWidth);

  /// 该档位对应的内容区最大宽度。
  final double maxWidth;
}

/// 纯局部宽度驱动的页面边距与限宽计算工具。
///
/// 全部方法仅接收 `LayoutBuilder` 提供的局部可用宽度，不读取 `MediaQuery`
/// 视口尺寸，也不按操作系统分支。
abstract final class LumaPageMetrics {
  /// 按局部可用宽度返回最小水平页边距（20 / 28 / 32dp）。
  static double horizontalPadding(double width) =>
      LumaLayout.pageHorizontalPadding(width);

  /// 计算将内容居中并限制在 [maxWidth] 内时单侧应留出的水平内缩距离。
  ///
  /// 当局部宽度不足以容纳两倍最小边距时，自动钳制到 `width / 2` 以防负宽。
  static double sideInset(
    double width, {
    double maxWidth = LumaLayout.contentMaxWidth,
  }) {
    if (width <= 0) return 0;
    final minPadding = horizontalPadding(width);
    final centeredInset = (width - maxWidth) / 2;
    final raw = math.max(minPadding, centeredInset);
    return math.min(raw, width / 2);
  }

  /// 计算扣除双侧 [sideInset] 后的实际可用内容宽度，保证非负且不超过 [maxWidth]。
  static double contentWidth(
    double width, {
    double maxWidth = LumaLayout.contentMaxWidth,
  }) {
    final inset = sideInset(width, maxWidth: maxWidth);
    return math.max(0, width - inset * 2);
  }
}

/// 向页面子树透传当前最大内容宽度与 Sliver 水平留白状态，供顶栏自动对齐。
class LumaPageScope extends InheritedWidget {
  /// 创建页面宽度作用域。
  const LumaPageScope({
    super.key,
    required this.maxWidth,
    this.sliverHorizontalInsetApplied = false,
    required super.child,
  });

  /// 当前页面生效的最大内容宽度。
  final double maxWidth;

  /// 外层 [LumaPage.slivers] 是否已通过 `SliverPadding` 施加水平内缩。
  final bool sliverHorizontalInsetApplied;

  /// 读取最近的页面宽度作用域；页面外部调用时返回 null。
  static LumaPageScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LumaPageScope>();

  @override
  bool updateShouldNotify(LumaPageScope oldWidget) =>
      maxWidth != oldWidget.maxWidth ||
      sliverHorizontalInsetApplied != oldWidget.sliverHorizontalInsetApplied;
}

/// 轻影页面统一骨架，提供一致的 `canvas` 底色、状态栏前景色同步、安全区、限宽居中与可选滚动刷新。
///
/// 普通页面使用默认构造传入 [child]；可滚动多区块页面使用 [LumaPage.slivers]
/// 构建 `CustomScrollView`，滚动条保持贴近视口边缘，内容自动按档位居中限宽。
class LumaPage extends StatelessWidget {
  /// 创建常规单内容区页面骨架。
  const LumaPage({
    super.key,
    this.topBar,
    required Widget child,
    this.bottomBar,
    this.width = LumaPageWidth.standard,
    this.maxWidth,
    this.backgroundColor,
    this.useSafeArea = true,
    this.applyHorizontalPadding = true,
    this.resizeToAvoidBottomInset,
  }) : _child = child,
       _slivers = null,
       onRefresh = null,
       controller = null,
       scrollKey = null,
       physics = null,
       cacheExtent = null,
       bottomPadding = 0;

  /// 创建基于 `CustomScrollView` 的 Sliver 页面骨架，支持下拉刷新与统一限宽。
  const LumaPage.slivers({
    super.key,
    this.topBar,
    required List<Widget> slivers,
    this.bottomBar,
    this.width = LumaPageWidth.standard,
    this.maxWidth,
    this.backgroundColor,
    this.useSafeArea = true,
    this.applyHorizontalPadding = true,
    this.onRefresh,
    this.controller,
    this.scrollKey,
    this.physics,
    this.cacheExtent = LumaLayout.scrollCacheExtent,
    this.bottomPadding = LumaLayout.pagePaddingBottom,
    this.resizeToAvoidBottomInset,
  }) : _child = null,
       _slivers = slivers;

  /// 固定在页面顶部的栏位（如 `LumaTopBar.large` 或 `LumaTopBar.detail`）。
  final Widget? topBar;

  /// 固定在页面底部的操作或导航栏。
  final Widget? bottomBar;

  /// 页面最大宽度语义档位，默认 [LumaPageWidth.standard]。
  final LumaPageWidth width;

  /// 显式覆盖最大宽度；为空时取 [width.maxWidth]。
  final double? maxWidth;

  /// 页面画布底色；为空时读取 `context.lumaSurfaces.canvas`。
  final Color? backgroundColor;

  /// 是否自动避让系统安全区（刘海、状态栏与手势条），默认开启。
  final bool useSafeArea;

  /// 是否自动施加基于 [LumaPageMetrics.sideInset] 的水平边距与居中限宽。
  final bool applyHorizontalPadding;

  /// 下拉刷新回调，仅 [LumaPage.slivers] 使用；非空时外包 `RefreshIndicator`。
  final Future<void> Function()? onRefresh;

  /// 可选滚动控制器，仅 [LumaPage.slivers] 使用。
  final ScrollController? controller;

  /// 透传给 `CustomScrollView` 的键，便于状态恢复与测试定位。
  final Key? scrollKey;

  /// 自定义滚动物理效果；有 [onRefresh] 且未指定时自动启用始终可滚物理效果。
  final ScrollPhysics? physics;

  /// Sliver 预渲染缓存区，默认 [LumaLayout.scrollCacheExtent]。
  final double? cacheExtent;

  /// Sliver 列表尾部留白高度，默认 [LumaLayout.pagePaddingBottom]。
  final double bottomPadding;

  /// 是否随软键盘弹起调整底部内缩，透传给内部 `Scaffold`。
  final bool? resizeToAvoidBottomInset;

  final Widget? _child;
  final List<Widget>? _slivers;

  double get _effectiveMaxWidth => maxWidth ?? width.maxWidth;

  Widget _buildSliverBody(
    BuildContext context,
    double availableWidth,
    LumaSurfaces surfaces,
  ) {
    final inset = applyHorizontalPadding
        ? LumaPageMetrics.sideInset(
            availableWidth,
            maxWidth: _effectiveMaxWidth,
          )
        : 0.0;
    final horizontalPadding = EdgeInsets.symmetric(horizontal: inset);
    final paddedSlivers = <Widget>[
      for (final sliver in _slivers!)
        if (inset > 0)
          SliverPadding(padding: horizontalPadding, sliver: sliver)
        else
          sliver,
      if (bottomPadding > 0)
        SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
    ];

    final effectivePhysics =
        physics ??
        (onRefresh != null ? const AlwaysScrollableScrollPhysics() : null);

    Widget scrollView = CustomScrollView(
      key: scrollKey,
      controller: controller,
      physics: effectivePhysics,
      cacheExtent: cacheExtent,
      slivers: paddedSlivers,
    );

    if (onRefresh != null) {
      scrollView = RefreshIndicator(
        onRefresh: onRefresh!,
        color: surfaces.accent,
        backgroundColor: surfaces.raised,
        child: scrollView,
      );
    }

    return LumaPageScope(
      maxWidth: _effectiveMaxWidth,
      sliverHorizontalInsetApplied: inset > 0,
      child: scrollView,
    );
  }

  Widget _buildBoxBody(double availableWidth) {
    final inset = applyHorizontalPadding
        ? LumaPageMetrics.sideInset(
            availableWidth,
            maxWidth: _effectiveMaxWidth,
          )
        : 0.0;
    final content = SizedBox(width: double.infinity, child: _child);
    if (inset <= 0) return content;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final resolvedBg = backgroundColor ?? surfaces.canvas;
    // 自定义顶栏不自动同步系统状态栏样式，按实际页面底色亮度显式声明图标反色。
    final overlayStyle =
        ThemeData.estimateBrightnessForColor(resolvedBg) == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        final body = _slivers != null
            ? _buildSliverBody(context, constraints.maxWidth, surfaces)
            : _buildBoxBody(constraints.maxWidth);
        if (topBar == null) return body;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            topBar!,
            Expanded(child: body),
          ],
        );
      },
    );

    if (useSafeArea) {
      content = SafeArea(bottom: bottomBar == null, child: content);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: resolvedBg,
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
        body: LumaPageScope(maxWidth: _effectiveMaxWidth, child: content),
        bottomNavigationBar: bottomBar,
      ),
    );
  }
}
