// 轻影键值信息卡与紧凑指标概览条原语，统一详情元数据与状态摘要排版。
// 均基于单张 LumaSurface 与 LumaIconWell 构建，窄屏与大字号下自动安全换行不溢出。
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'luma_surface.dart';

/// 键值信息项与概览指标项共用的不可变数据结构。
@immutable
class LumaKeyValueEntry {
  /// 创建一条键值或指标项。
  const LumaKeyValueEntry({
    required this.label,
    required this.value,
    this.icon,
    this.iconColor,
    this.iconAccent = false,
  });

  /// 左侧或上方键名文案。
  final String label;

  /// 右侧或下方数值文案。
  final String value;

  /// 可选图标；在 [LumaKeyValueList] 中作行前小图标，在 [LumaOverviewStrip] 中包为软底图标井。
  final IconData? icon;

  /// 可选自定义图标色，透传给图标或图标井。
  final Color? iconColor;

  /// 是否在图标井中采用琥珀强调色。
  final bool iconAccent;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LumaKeyValueEntry &&
          label == other.label &&
          value == other.value &&
          icon == other.icon &&
          iconColor == other.iconColor &&
          iconAccent == other.iconAccent;

  @override
  int get hashCode => Object.hash(label, value, icon, iconColor, iconAccent);
}

/// 单张 [LumaSurface] 内左键右值两列排布的元信息列表。
///
/// 键名使用 `muted`、数值使用 `ink`，行间以 1px `surfaces.hairline` 柔和分隔；
/// 当窄屏叠加极大字体缩放时自动转为上下排布，避免双列被压碎或横向溢出。
class LumaKeyValueList extends StatelessWidget {
  /// 创建键值信息卡。
  const LumaKeyValueList({
    super.key,
    required this.entries,
    this.title,
    this.radius = LumaRadii.card,
    this.elevation = LumaElevationLevel.card,
    this.valueMaxLines,
  });

  /// 待展示的键值列表；为空时不渲染空白卡片。
  final List<LumaKeyValueEntry> entries;

  /// 可选卡片上方 muted 标题。
  final String? title;

  /// 卡片圆角，默认 [LumaRadii.card]。
  final double radius;

  /// 卡片阴影层级，默认 [LumaElevationLevel.card]。
  final LumaElevationLevel elevation;

  /// 数值文本最大行数；为空时允许安全多行换行，非空时超出显示省略号。
  final int? valueMaxLines;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;

    final card = LumaSurface(
      radius: radius,
      padding: EdgeInsets.zero,
      elevation: elevation,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            _KeyValueRow(entry: entries[i], valueMaxLines: valueMaxLines),
            if (i < entries.length - 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.md),
                child: SizedBox(
                  height: LumaStroke.hairline,
                  width: double.infinity,
                  child: ColoredBox(color: surfaces.hairline),
                ),
              ),
          ],
        ],
      ),
    );

    if (title == null || title!.isEmpty) return card;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: LumaSpacing.md,
            end: LumaSpacing.md,
            bottom: LumaSpacing.xs,
          ),
          child: Text(
            title!,
            style: theme.textTheme.labelMedium?.copyWith(color: surfaces.muted),
          ),
        ),
        card,
      ],
    );
  }
}

/// 单张 [LumaSurface] 内均匀排布 2–3 项紧凑指标的概览条。
///
/// 宽屏以横向三栏展示（软底小图标井 + 小 muted 标签 + 粗体数值，栏间以细竖线隔开）；
/// 窄屏或大字号缩放时自动切换为纵向紧凑三栏或安全换行布局，避免裁切与溢出。
class LumaOverviewStrip extends StatelessWidget {
  /// 创建紧凑指标概览条。
  const LumaOverviewStrip({
    super.key,
    required this.entries,
    this.radius = LumaRadii.card,
    this.elevation = LumaElevationLevel.card,
    this.padding = const EdgeInsets.symmetric(
      horizontal: LumaSpacing.md,
      vertical: LumaSpacing.sm,
    ),
  });

  /// 指标项列表，推荐 2–3 项。
  final List<LumaKeyValueEntry> entries;

  /// 外层卡片圆角，默认 [LumaRadii.card]。
  final double radius;

  /// 外层卡片阴影层级，默认 [LumaElevationLevel.card]。
  final LumaElevationLevel elevation;

  /// 卡片内边距，默认水平 16dp、垂直 12dp。
  final EdgeInsetsGeometry padding;

  static const _dividerSlotWidth = 13.0;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();

    final surfaces = context.lumaSurfaces;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

    return LumaSurface(
      radius: radius,
      elevation: elevation,
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final count = entries.length;
          final dividerTotal = math.max(0, count - 1) * _dividerSlotWidth;
          final minHorizontalCell = 148.0 * textScale;
          final minStackedCell = 72.0 * textScale;

          if (width >= count * minHorizontalCell + dividerTotal) {
            return _buildEqualRow(surfaces, horizontalItem: true);
          }
          if (width >= count * minStackedCell + dividerTotal) {
            return _buildEqualRow(surfaces, horizontalItem: false);
          }

          // 极窄视口叠加极大字号时回退为流式换行，每项保持图标+文案清晰可读。
          return Wrap(
            spacing: LumaSpacing.md,
            runSpacing: LumaSpacing.sm,
            children: [
              for (final entry in entries)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: math.max(0, width)),
                  child: _OverviewMetricItem(
                    entry: entry,
                    horizontal: true,
                    shrinkWrap: true,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEqualRow(LumaSurfaces surfaces, {required bool horizontalItem}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                width: LumaStroke.hairline,
                height: 28,
                child: ColoredBox(color: surfaces.hairline),
              ),
            ),
          Expanded(
            child: _OverviewMetricItem(
              entry: entries[i],
              horizontal: horizontalItem,
              shrinkWrap: false,
            ),
          ),
        ],
      ],
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({required this.entry, required this.valueMaxLines});

  final LumaKeyValueEntry entry;
  final int? valueMaxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final scaledBody = MediaQuery.textScalerOf(context).scale(14);

    final labelStyle = theme.textTheme.bodyMedium?.copyWith(
      color: surfaces.muted,
    );
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      color: surfaces.ink,
      fontWeight: FontWeight.w500,
    );

    Widget buildLabel() {
      if (entry.icon == null) {
        return Text(entry.label, style: labelStyle);
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            entry.icon,
            size: LumaIconSize.status,
            color: entry.iconColor ?? surfaces.muted,
          ),
          const SizedBox(width: LumaSpacing.xs),
          Flexible(child: Text(entry.label, style: labelStyle)),
        ],
      );
    }

    Widget buildValue({required TextAlign align}) => Text(
      entry.value,
      textAlign: align,
      softWrap: true,
      maxLines: valueMaxLines,
      overflow: valueMaxLines != null
          ? TextOverflow.ellipsis
          : TextOverflow.visible,
      style: valueStyle,
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: LumaLayout.minTapTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LumaSpacing.md,
          vertical: LumaSpacing.sm,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useStacked = constraints.maxWidth < 280 && scaledBody >= 26;
            if (useStacked) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildLabel(),
                  const SizedBox(height: LumaSpacing.xxs),
                  buildValue(align: TextAlign.start),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  flex: 2,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: buildLabel(),
                  ),
                ),
                const SizedBox(width: LumaSpacing.sm),
                Expanded(flex: 3, child: buildValue(align: TextAlign.end)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OverviewMetricItem extends StatelessWidget {
  const _OverviewMetricItem({
    required this.entry,
    required this.horizontal,
    required this.shrinkWrap,
  });

  final LumaKeyValueEntry entry;
  final bool horizontal;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;

    final iconWell = entry.icon != null
        ? LumaIconWell(
            icon: entry.icon!,
            size: 32,
            iconSize: 16,
            accent: entry.iconAccent,
            color: entry.iconColor,
          )
        : null;

    final labelWidget = Text(
      entry.label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(color: surfaces.muted),
    );

    final valueWidget = Text(
      entry.value,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: surfaces.ink,
      ),
    );

    if (horizontal) {
      final textColumn = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [labelWidget, const SizedBox(height: 2), valueWidget],
      );
      return Row(
        mainAxisSize: shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (iconWell != null) ...[iconWell, const SizedBox(width: 10)],
          if (shrinkWrap)
            Flexible(child: textColumn)
          else
            Expanded(child: textColumn),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (iconWell != null) ...[iconWell, const SizedBox(height: 6)],
        labelWidget,
        const SizedBox(height: 2),
        valueWidget,
      ],
    );
  }
}
