// 轻影顶部导航栏原语，彻底替代裸 Material AppBar 与 SliverAppBar。
// 提供大标题栏、详情对称返回栏与 Sliver 顶栏，无底部分割线与滚动变色闪烁，
// 并严格遵守详情浮起返回钮在深浅主题均保持近白底深色图标的视觉不变量。
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../interaction/luma_focusable_surface.dart';
import 'luma_page.dart';

/// 大标题顶栏扩展区构建器，按局部可用宽度与文字缩放决定单行内联或双行堆叠。
///
/// [isInline] 为 true 时位于大标题右侧与右侧操作钮之间，与两者垂直居中齐平；
/// 为 false 时独立落于标题行下方，享有完整 [contentWidth] 宽度。
typedef LumaTopBarBottomBuilder =
    Widget Function(BuildContext context, bool isInline, double contentWidth);

/// 轻影顶部栏，按场景提供 [LumaTopBar.large] 大标题形态与 [LumaTopBar.detail] 详情形态。
///
/// 自动读取外层 [LumaPageScope] 的最大宽度并按 `LayoutBuilder` 局部约束计算水平边距，
/// 也可通过 [maxWidth] 单独覆盖。
class LumaTopBar extends StatelessWidget {
  /// 创建大标题顶部栏：28/600 标题、可选 muted 副标题、左侧前导位与右侧动作区。
  ///
  /// 传入 [onScrollToTop] 后，标题区域支持点击、双击及键盘回车触发回顶，
  /// 并附带「回到顶部」语义标签与不小于 48dp 的触控高度。
  /// 传入 [bottomBuilder] 时，当局部内容宽度达到 [inlineBottomBreakpoint]（按文字缩放
  /// 等比放大）且无副标题，扩展区将自动并入大标题同一行与操作按钮垂直居中对齐。
  const LumaTopBar.large({
    super.key,
    required String this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.onScrollToTop,
    this.bottom,
    this.bottomBuilder,
    this.inlineBottomBreakpoint = LumaLayout.actionWidthBreakpoint,
    this.maxWidth,
    this.focusBorderWidth = 2,
  }) : assert(
         bottom == null || bottomBuilder == null,
         'bottom 与 bottomBuilder 不能同时传入',
       ),
       _variant = _LumaTopBarVariant.large,
       onBack = null,
       backButtonKey = null,
       floatingBack = false,
       _applyHorizontalInset = true;

  /// 创建详情顶部栏：左侧返回钮、居中标题与右侧视觉对称操作区。
  ///
  /// [floatingBack] 为 true 时用于详情封面之上，深浅主题一律保持 44dp
  /// [LumaColors.brandPaper] 近白圆底与 [LumaColors.brandGraphite] 深色图标；
  /// 非浮起态使用 36dp 圆角矩形 `surfaces.raised`、`surfaces.controlBorder` 微描边、
  /// `elevation.control` 贴地微影与 `surfaces.ink`。
  const LumaTopBar.detail({
    super.key,
    this.title,
    this.onBack,
    this.backButtonKey,
    this.floatingBack = false,
    this.actions = const [],
    this.maxWidth,
    this.focusBorderWidth = 2,
  }) : _variant = _LumaTopBarVariant.detail,
       subtitle = null,
       leading = null,
       onScrollToTop = null,
       bottom = null,
       bottomBuilder = null,
       inlineBottomBreakpoint = LumaLayout.actionWidthBreakpoint,
       _applyHorizontalInset = true;

  /// 供 [LumaSliverTopBar] 内部复用大标题排版，按需跳过已被外层施加的水平边距。
  const LumaTopBar._sliverLarge({
    required String this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.onScrollToTop,
    this.bottom,
    this.bottomBuilder,
    this.inlineBottomBreakpoint = LumaLayout.actionWidthBreakpoint,
    this.maxWidth,
    this.focusBorderWidth = 2,
    required bool applyHorizontalInset,
  }) : assert(
         bottom == null || bottomBuilder == null,
         'bottom 与 bottomBuilder 不能同时传入',
       ),
       _variant = _LumaTopBarVariant.large,
       onBack = null,
       backButtonKey = null,
       floatingBack = false,
       _applyHorizontalInset = applyHorizontalInset;

  final _LumaTopBarVariant _variant;
  final bool _applyHorizontalInset;

  /// 顶部栏主标题；详情栏可为空（例如纯浮起返回场景）。
  final String? title;

  /// 大标题下方可选说明文案，以 `muted` 色展示。
  final String? subtitle;

  /// 大标题左侧可选前导组件（如品牌符号）。
  final Widget? leading;

  /// 右侧操作按钮列表，按钮之间自动以 [LumaSpacing.xs] 隔开。
  final List<Widget> actions;

  /// 点击或双击大标题时的回顶回调。
  final VoidCallback? onScrollToTop;

  /// 大标题栏底部可选静态扩展区（如筛选胶囊条或搜索栏），始终折行显示在标题下方。
  final Widget? bottom;

  /// 大标题栏响应式扩展区构建器；宽屏合并进标题同行，窄屏折行铺开。
  final LumaTopBarBottomBuilder? bottomBuilder;

  /// [bottomBuilder] 合并为单行所需的最小局部内容宽度，随文字缩放等比放宽。
  final double inlineBottomBreakpoint;

  /// 详情栏返回回调；为空时默认执行 `Navigator.maybePop`。
  final VoidCallback? onBack;

  /// 返回按钮的测试/语义定位键。
  final Key? backButtonKey;

  /// 是否为覆盖在作品详情 Hero 封面之上的浮起返回栏。
  final bool floatingBack;

  /// 显式覆盖水平居中最大宽度；为空时继承外层 [LumaPageScope]。
  final double? maxWidth;

  /// 键盘焦点描边宽度，默认 2dp，TV 端可传入 [LumaTvLayout.focusStroke]。
  final double focusBorderWidth;

  @override
  Widget build(BuildContext context) {
    final effectiveMaxWidth =
        maxWidth ??
        LumaPageScope.maybeOf(context)?.maxWidth ??
        LumaLayout.contentMaxWidth;

    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = _applyHorizontalInset
            ? LumaPageMetrics.sideInset(
                constraints.maxWidth,
                maxWidth: effectiveMaxWidth,
              )
            : 0.0;
        return switch (_variant) {
          _LumaTopBarVariant.large => _buildLarge(
            context,
            inset,
            constraints.maxWidth,
          ),
          _LumaTopBarVariant.detail => _buildDetail(context, inset),
        };
      },
    );
  }

  Widget _buildLarge(BuildContext context, double inset, double maxWidth) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final contentWidth = math.max(0.0, maxWidth - inset * 2);
    final textScale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
      1.0,
      3.0,
    );
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
    final useInlineBottom =
        bottomBuilder != null &&
        !hasSubtitle &&
        contentWidth >= inlineBottomBreakpoint * textScale;

    Widget titleBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title ?? '',
          maxLines: useInlineBottom ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: surfaces.ink,
          ),
        ),
        if (hasSubtitle) ...[
          const SizedBox(height: LumaSpacing.xxs),
          Text(
            subtitle!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(color: surfaces.muted),
          ),
        ],
      ],
    );

    if (onScrollToTop != null) {
      titleBlock = LumaFocusableSurface(
        label: '回到顶部',
        onActivate: onScrollToTop!,
        borderRadius: BorderRadius.circular(LumaRadii.small),
        focusBorderWidth: focusBorderWidth,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: LumaLayout.minTapTarget,
            minHeight: LumaLayout.minTapTarget,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: useInlineBottom ? 1.0 : null,
            child: titleBlock,
          ),
        ),
      );
    } else {
      titleBlock = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: LumaLayout.minTapTarget),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: useInlineBottom ? 1.0 : null,
          child: titleBlock,
        ),
      );
    }

    if (useInlineBottom) {
      titleBlock = ConstrainedBox(
        constraints: BoxConstraints(maxWidth: contentWidth * 0.35),
        child: titleBlock,
      );
    }

    final stackedBottom = !useInlineBottom
        ? (bottomBuilder?.call(context, false, contentWidth) ?? bottom)
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        inset,
        LumaLayout.pagePaddingTop,
        inset,
        LumaSpacing.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: LumaSpacing.sm),
              ],
              if (useInlineBottom) ...[
                titleBlock,
                const SizedBox(width: LumaSpacing.lg),
                Expanded(child: bottomBuilder!(context, true, contentWidth)),
              ] else
                Expanded(child: titleBlock),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: LumaSpacing.xs),
                _ActionGroup(actions: actions),
              ],
            ],
          ),
          if (stackedBottom != null) ...[
            const SizedBox(height: LumaSpacing.sm),
            stackedBottom,
          ],
        ],
      ),
    );
  }

  Widget _buildDetail(BuildContext context, double inset) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;

    void handleBack() {
      if (onBack != null) {
        onBack!();
        return;
      }
      Navigator.of(context).maybePop();
    }

    final backButton = _DetailBackButton(
      key: backButtonKey,
      floatingBack: floatingBack,
      focusBorderWidth: focusBorderWidth,
      onActivate: handleBack,
    );

    final hasTitle = title != null && title!.isNotEmpty;
    final Widget trailingWidget = actions.isNotEmpty
        ? _ActionGroup(actions: actions)
        : const SizedBox(
            width: LumaLayout.minTapTarget,
            height: LumaLayout.minTapTarget,
          );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        inset,
        LumaSpacing.xs,
        inset,
        LumaSpacing.xs,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: LumaLayout.minTapTarget),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            backButton,
            Expanded(
              child: hasTitle
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: LumaSpacing.xs,
                      ),
                      child: Text(
                        title!,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: surfaces.ink,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            trailingWidget,
          ],
        ),
      ),
    );
  }
}

/// 供 `CustomScrollView` 使用的大标题 Sliver 顶栏。
///
/// 不依赖 `SliverAppBar`，无分割线与滚动着色闪烁；位于 [LumaPage.slivers]
/// 内时自动感知外层 `SliverPadding`，避免重复叠加水平边距。
class LumaSliverTopBar extends StatelessWidget {
  /// 创建大标题 Sliver 顶栏。
  const LumaSliverTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.onScrollToTop,
    this.bottom,
    this.bottomBuilder,
    this.inlineBottomBreakpoint = LumaLayout.actionWidthBreakpoint,
    this.maxWidth,
    this.focusBorderWidth = 2,
  }) : assert(
         bottom == null || bottomBuilder == null,
         'bottom 与 bottomBuilder 不能同时传入',
       );

  /// 主标题文案。
  final String title;

  /// 可选副标题文案。
  final String? subtitle;

  /// 可选左侧前导组件。
  final Widget? leading;

  /// 右侧按钮组。
  final List<Widget> actions;

  /// 点击或双击标题触发的回顶回调。
  final VoidCallback? onScrollToTop;

  /// 标题栏下方可选静态扩展组件。
  final Widget? bottom;

  /// 标题栏响应式扩展区构建器；宽屏合并进标题同行，窄屏折行铺开。
  final LumaTopBarBottomBuilder? bottomBuilder;

  /// [bottomBuilder] 合并为单行所需的最小局部内容宽度。
  final double inlineBottomBreakpoint;

  /// 显式覆盖水平最大宽度；为空时继承外层 [LumaPageScope]。
  final double? maxWidth;

  /// 键盘焦点描边宽度，默认 2dp。
  final double focusBorderWidth;

  @override
  Widget build(BuildContext context) {
    final insetApplied =
        LumaPageScope.maybeOf(context)?.sliverHorizontalInsetApplied ?? false;
    return SliverToBoxAdapter(
      child: LumaTopBar._sliverLarge(
        title: title,
        subtitle: subtitle,
        leading: leading,
        actions: actions,
        onScrollToTop: onScrollToTop,
        bottom: bottom,
        bottomBuilder: bottomBuilder,
        inlineBottomBreakpoint: inlineBottomBreakpoint,
        maxWidth: maxWidth,
        focusBorderWidth: focusBorderWidth,
        applyHorizontalInset: !insetApplied,
      ),
    );
  }
}

enum _LumaTopBarVariant { large, detail }

/// 统一排列顶栏右侧操作按钮，保持 [LumaSpacing.xs] 间距。
class _ActionGroup extends StatelessWidget {
  const _ActionGroup({required this.actions});

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: LumaSpacing.xs),
          actions[i],
        ],
      ],
    );
  }
}

/// 详情顶栏返回钮：浮起态保留 44dp 近白圆盘，常规态采用 36dp 圆角矩形表面，触控区均为 48dp。
class _DetailBackButton extends StatelessWidget {
  const _DetailBackButton({
    super.key,
    required this.floatingBack,
    required this.focusBorderWidth,
    required this.onActivate,
  });

  final bool floatingBack;
  final double focusBorderWidth;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    // 浮起返回钮跨深浅主题锁定为 44dp 近白圆底配深石墨图标，保证亮/暗封面均清晰可读。
    final visualSize = floatingBack ? 44.0 : LumaLayout.iconButtonSize;
    final bgColor = floatingBack ? LumaColors.brandPaper : surfaces.raised;
    final iconColor = floatingBack ? LumaColors.brandGraphite : surfaces.ink;
    final iconSize = floatingBack ? LumaIconSize.compact : 18.0;
    final focusRadius = BorderRadius.circular(
      floatingBack ? LumaRadii.pill : LumaRadii.control,
    );
    final decoration = floatingBack
        ? BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
            boxShadow: elevation.float,
          )
        : BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(LumaRadii.control),
            boxShadow: elevation.control,
            border: Border.all(
              color: surfaces.controlBorder,
              width: LumaStroke.hairline,
            ),
          );

    return SizedBox(
      width: LumaLayout.minTapTarget,
      height: LumaLayout.minTapTarget,
      child: LumaFocusableSurface(
        label: '返回',
        onActivate: onActivate,
        borderRadius: focusRadius,
        focusBorderWidth: focusBorderWidth,
        child: Center(
          child: SizedBox(
            width: visualSize,
            height: visualSize,
            child: DecoratedBox(
              decoration: decoration,
              child: Center(
                child: Icon(
                  Icons.arrow_back_rounded,
                  size: iconSize,
                  color: iconColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
