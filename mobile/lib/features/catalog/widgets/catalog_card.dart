import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../shared/interaction/luma_focusable_surface.dart';
import '../../../shared/media/authenticated_media_image.dart';
import '../../../shared/media/cover_progress_bar.dart';
import '../../../shared/media/media_card.dart';

/// 打开作品详情，并可携带来源海报的 Hero 标签。
typedef CatalogOpenCallback =
    void Function(CatalogItem item, {String? heroTag});

class CatalogCard extends StatelessWidget {
  /// 构建作品卡片；提供 [heroTag] 时海报会参与到详情页的共享元素过渡。
  const CatalogCard({
    super.key,
    required this.item,
    required this.onTap,
    this.heroTag,
    this.focusId,
    this.autofocus = false,
    this.onFocusChange,
    this.focusBorderWidth = 2,
  });

  final CatalogItem item;
  final VoidCallback onTap;
  final String? heroTag;

  /// TV 集合内的稳定身份；非空时改用 LumaFocusableSurface 承载焦点描边，
  /// 普通端保持既有 InkWell 视觉。
  final String? focusId;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;
  final double focusBorderWidth;

  /// 为作品海报生成稳定标签；不同列表路由可通过 [scope] 隔离，避免整屏海报同时飞行。
  static String heroTagFor(CatalogItem item, {String? scope}) => scope == null
      ? 'catalog-${item.kind.name}-${item.id}'
      : 'catalog-$scope-${item.kind.name}-${item.id}';

  /// 让海报沿最短直线路径缩放，避免起点与落点接近时出现弧线漂移。
  static RectTween straightRectTween(Rect? begin, Rect? end) =>
      RectTween(begin: begin, end: end);

  /// Hero 飞行期间保留列表端海报，避免详情大图或反向来源尚未解码时闪回占位。
  static Widget preserveSourceHeroFlight(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final endpoint = flightDirection == HeroFlightDirection.push
        ? fromHeroContext.widget as Hero
        : toHeroContext.widget as Hero;
    return endpoint.child;
  }

  /// 标题一行加副标题一行的文字区实测高度，供货架与网格计算行高。
  static double textDetailsHeight(BuildContext context) =>
      MediaCard.textDetailsHeight(context, titleLines: 1);

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final subtitle = item.kind == CatalogKind.series
        ? [
            '${item.episodeCount} 集',
            if (item.completedCount > 0) '已看 ${item.completedCount} 集',
          ].join(' · ')
        : [
            if (item.year != null) '${item.year}',
            if (item.completed) '已看完',
          ].join(' · ');
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final dpr = MediaQuery.devicePixelRatioOf(context);
              final cacheWidth = (constraints.maxWidth * dpr).round().clamp(
                1,
                640,
              );
              final isTv = focusId != null;
              final coverRadius = BorderRadius.circular(LumaRadii.poster);
              // TV 由 TvArtworkFocus 统一裁剪；普通端带 Hero 时仅裁剪海报与进度条底角，避免嵌套 ClipRRect。
              final clipArtworkForHero = !isTv && heroTag != null;
              final artworkContent = Material(
                type: MaterialType.transparency,
                child: AuthenticatedMediaImage(
                  path: item.posterUrl,
                  cacheWidth: cacheWidth,
                  fallback: ColoredBox(
                    color: surfaces.sunken,
                    child: Icon(
                      item.kind == CatalogKind.movie
                          ? Icons.movie_outlined
                          : Icons.tv_outlined,
                      size: LumaIconSize.emptyState,
                      color: surfaces.muted,
                    ),
                  ),
                ),
              );
              final artwork = clipArtworkForHero
                  ? ClipRRect(borderRadius: coverRadius, child: artworkContent)
                  : artworkContent;
              final poster = Stack(
                fit: StackFit.expand,
                children: [
                  if (heroTag == null)
                    artwork
                  else
                    Hero(
                      tag: heroTag!,
                      createRectTween: straightRectTween,
                      flightShuttleBuilder: preserveSourceHeroFlight,
                      child: artwork,
                    ),
                  if (item.progress > 0 && !item.completed)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: clipArtworkForHero
                          ? ClipRRect(
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(LumaRadii.poster),
                              ),
                              child: CoverProgressBar(progress: item.progress),
                            )
                          : CoverProgressBar(progress: item.progress),
                    ),
                ],
              );
              if (isTv) {
                return TvArtworkFocus(borderRadius: coverRadius, child: poster);
              }
              return LumaCoverLift(
                borderRadius: coverRadius,
                child: clipArtworkForHero
                    ? poster
                    : ClipRRect(borderRadius: coverRadius, child: poster),
              );
            },
          ),
        ),
        const SizedBox(height: LumaSpacing.xs),
        Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(color: surfaces.ink),
        ),
        const SizedBox(height: LumaSpacing.xxs),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: surfaces.muted),
        ),
      ],
    );
    // TV 路径：封面自己画焦点，语义与激活行为仍由表面提供。
    if (focusId != null) {
      return LumaFocusableSurface(
        label: subtitle.isEmpty ? item.title : '${item.title}，$subtitle',
        onActivate: onTap,
        borderRadius: BorderRadius.circular(LumaRadii.poster),
        focusId: focusId,
        autofocus: autofocus,
        onFocusChange: onFocusChange,
        focusBorderWidth: focusBorderWidth,
        paintFocusBorder: false,
        child: content,
      );
    }
    return LumaFocusableSurface(
      label: subtitle.isEmpty ? item.title : '${item.title}，$subtitle',
      onActivate: onTap,
      borderRadius: BorderRadius.circular(LumaRadii.poster),
      paintHoverFill: false,
      child: content,
    );
  }
}
