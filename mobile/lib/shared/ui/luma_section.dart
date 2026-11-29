// 轻影内容分区标题栏原语，用于首页货架、媒体库与详情页区块分隔。
// 使用 LumaFocusableSurface 提供右侧「全部」幽灵链接的触控与键盘聚焦能力。
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../interaction/luma_focusable_surface.dart';

/// 分区标题栏：左侧 18/600 标题与可选副标题，右侧支持幽灵「全部」链接或自定义操作。
///
/// 内置的「全部」操作通过 [LumaFocusableSurface] 驱动，触控区不少于 48dp，
/// 并在窄屏或大字号下对链接最大宽度设限，避免挤压标题造成横向溢出。
class LumaSection extends StatelessWidget {
  /// 创建分区标题栏。
  const LumaSection({
    super.key,
    required this.title,
    this.subtitle,
    this.seeAllLabel = '全部',
    this.onSeeAll,
    this.trailing,
    this.padding = EdgeInsets.zero,
    this.focusBorderWidth = 2,
  });

  /// 分区标题，以 18px SemiBold 渲染。
  final String title;

  /// 可选说明副标题，以 `muted` 色渲染。
  final String? subtitle;

  /// 右侧幽灵链接文案，默认「全部」，仅在 [onSeeAll] 非空且 [trailing] 为空时生效。
  final String seeAllLabel;

  /// 点击右侧「全部」链接的回调。
  final VoidCallback? onSeeAll;

  /// 自定义右侧控件；提供时优先于 [onSeeAll]。
  final Widget? trailing;

  /// 外层留白，默认无额外边距。
  final EdgeInsetsGeometry padding;

  /// 键盘焦点描边宽度，默认 2dp，TV 端可传入 [LumaTvLayout.focusStroke]。
  final double focusBorderWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;

    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxTrailingWidth = constraints.hasBoundedWidth
              ? math.max(LumaLayout.minTapTarget, constraints.maxWidth * 0.45)
              : double.infinity;

          Widget? resolvedTrailing = trailing;
          if (resolvedTrailing == null && onSeeAll != null) {
            resolvedTrailing = ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxTrailingWidth),
              child: LumaFocusableSurface(
                label: seeAllLabel,
                onActivate: onSeeAll!,
                borderRadius: BorderRadius.circular(LumaRadii.small),
                focusBorderWidth: focusBorderWidth,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: LumaLayout.minTapTarget,
                    minHeight: LumaLayout.minTapTarget,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumaSpacing.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            seeAllLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: surfaces.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: LumaIconSize.status,
                          color: surfaces.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: surfaces.ink,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: LumaSpacing.xxs),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: surfaces.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (resolvedTrailing != null) ...[
                const SizedBox(width: LumaSpacing.xs),
                resolvedTrailing,
              ],
            ],
          );
        },
      ),
    );
  }
}
