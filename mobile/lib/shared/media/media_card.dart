// 媒体信息卡片：统一 16:9 横版画幅（可自定义比例供搜索照片方格复用），
// 去噪副标题并仅在桌面悬停或已收藏时显示轻盈收藏角标，保持单层圆角裁剪与清晰层级。
import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/theme.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';
import '../formatters/date_formatter.dart';
import '../formatters/duration_formatter.dart';
import '../formatters/resolution_formatter.dart';
import '../interaction/luma_focusable_surface.dart';
import 'cover_progress_bar.dart';
import 'luma_favorite_button.dart';
import 'media_artwork.dart';
import 'media_badge.dart';
import 'media_selection_marker.dart';

/// 视频和图片网格共用的信息卡片，封面、标题与元信息保持稳定的交互轮廓内距。
class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onFavorite,
    this.compact = false,
    this.heroTag,
    this.aspectRatio,
    this.focusNode,
    this.autofocus = false,
    this.onFocusChange,
    this.focusId,
    this.focusBorderWidth = 2,
    this.artworkFit,
    this.selectionMode = false,
    this.selected = false,
    this.onLongPress,
    this.alwaysShowFavorite = false,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onFavorite;
  final bool compact;
  final String? heroTag;

  /// 自定义封面宽高比；默认统一 16:9，搜索照片方格可传 1.0。
  final double? aspectRatio;

  /// TV 列表焦点参数，经 TV 网格/货架转发给 LumaFocusableSurface。
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;

  /// TV 集合内的稳定身份；普通端为空不参与集合注册。
  final String? focusId;

  /// 聚焦描边宽度；TV 传 LumaTvLayout.focusStroke。
  final double focusBorderWidth;

  /// 封面适配方式；为空保持默认 cover，TV 图片网格传 contain 统一画框。
  final BoxFit? artworkFit;

  /// 批量选择态：封面左上角渲染勾选标记；默认关闭不影响既有调用。
  final bool selectionMode;

  /// 当前项是否已选中；仅在 [selectionMode] 为 true 时生效。
  final bool selected;

  /// 长按回调；普通端封面长按转发给 LumaFocusableSurface。
  final VoidCallback? onLongPress;

  /// 是否始终显示收藏按钮；默认 false（仅桌面 hover 或已收藏时轻显，减少封面噪音与误触）。
  final bool alwaysShowFavorite;

  /// 按实际字体与文字缩放测量行高；容器每次构建测量一次，供全部卡片复用。
  static double textDetailsHeight(
    BuildContext context, {
    int titleLines = 2,
    TextStyle? titleStyle,
    TextStyle? subtitleStyle,
  }) {
    final theme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final title = titleStyle ?? theme.titleSmall!;
    final subtitle = subtitleStyle ?? theme.bodySmall!;
    final painter = TextPainter(
      text: TextSpan(text: '国Ag', style: title),
      textScaler: scaler,
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final titleHeight = painter.height.ceilToDouble();
    painter.text = TextSpan(text: '国Ag', style: subtitle);
    painter.layout();
    final subtitleHeight = painter.height.ceilToDouble();
    painter.dispose();
    return titleHeight * titleLines +
        subtitleHeight +
        LumaSpacing.xs +
        LumaSpacing.xxs;
  }

  /// 网格与货架按封面比例、文字区和视频内距计算行高；默认统一 16:9。
  static double heightForWidth(
    double width, {
    required double detailsHeight,
    double aspectRatio = 16 / 9,
  }) {
    const insets = LumaSpacing.xs * 2;
    return (width - insets) / aspectRatio + detailsHeight + insets;
  }

  /// 构建卡片副标题：仅输出语义分辨率档位与日期/格式，去除裸像素与冗余类型字样。
  static String subtitleFor(MediaItem item, {required bool television}) {
    final res = formatSemanticResolution(item.resolution);
    if (television) {
      return [
        if (res.isNotEmpty) res,
        if (item.type == MediaType.video && item.format.isNotEmpty)
          item.format.toUpperCase(),
      ].join(' · ');
    }
    if (item.type == MediaType.video) {
      return [
        if (res.isNotEmpty) res,
        formatMediaDate(item.addedAt),
      ].where((value) => value.isNotEmpty).join(' · ');
    }
    return [
      if (res.isNotEmpty) res,
      formatMediaDate(item.addedAt),
    ].where((value) => value.isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final duration = formatDuration(item.duration);
    final television =
        AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
    final surfaces = context.lumaSurfaces;
    const coverRadius = LumaRadii.cover;
    final interactionInset = !television && item.type == MediaType.video
        ? LumaSpacing.xs
        : 0.0;
    final artworkRadius = coverRadius > interactionInset
        ? coverRadius - interactionInset
        : coverRadius;
    final resolvedRatio = aspectRatio ?? (16 / 9);
    final showProgressBar = item.progress > 0 && item.type == MediaType.video;
    // 普通端带 Hero 且无底边进度条时由 MediaArtwork 自带圆角裁剪，其余情况交由外层单次裁剪。
    final clipArtwork = !television && heroTag != null && !showProgressBar;
    final artwork = MediaArtwork(
      item: item,
      borderRadius: clipArtwork ? artworkRadius : 0,
      useCardThumbnail: item.type == MediaType.video,
      fit: artworkFit ?? BoxFit.cover,
      cacheWidth: heroTag == null ? null : MediaArtwork.heroThumbnailCacheWidth,
      cacheHeight: heroTag != null && item.type == MediaType.video
          ? MediaArtwork.heroThumbnailCacheHeight
          : null,
    );
    final artworkWithHero = heroTag == null
        ? artwork
        : Hero(
            tag: heroTag!,
            flightShuttleBuilder: MediaArtwork.preserveSourceHeroFlight,
            child: artwork,
          );
    final subtitle = subtitleFor(item, television: television);
    return LumaFocusableSurface(
      label: item.title,
      onActivate: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(coverRadius),
      contentPadding: EdgeInsets.all(interactionInset),
      focusNode: focusNode,
      autofocus: autofocus,
      onFocusChange: onFocusChange,
      focusId: focusId,
      focusBorderWidth: focusBorderWidth,
      paintFocusBorder: !television,
      paintHoverFill: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: resolvedRatio,
            child: _TvCardArtwork(
              television: television,
              borderRadius: BorderRadius.circular(artworkRadius),
              clipChild: !clipArtwork,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  artworkWithHero,
                  if (item.type == MediaType.video && duration.isNotEmpty)
                    Positioned(
                      right: LumaSpacing.xs,
                      bottom: item.progress > 0
                          ? LumaSpacing.sm
                          : LumaSpacing.xs,
                      child: MediaBadge(label: duration),
                    ),
                  if (onFavorite != null)
                    _HoverFavoriteOverlay(
                      isFavorite: item.isFavorite,
                      alwaysVisible: alwaysShowFavorite,
                      onFavorite: onFavorite!,
                    ),
                  if (showProgressBar)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: CoverProgressBar(progress: item.progress),
                    ),
                  if (selectionMode)
                    Positioned(
                      left: LumaSpacing.xxs,
                      top: LumaSpacing.xxs,
                      child: MediaSelectionMarker(selected: selected),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: LumaSpacing.xs),
          Text(
            item.title,
            maxLines: compact ? 1 : 2,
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
      ),
    );
  }
}

/// 封面右上角收藏覆盖层：仅桌面悬停或已收藏时挂载，消除常态卡片视觉噪音与触控误触。
class _HoverFavoriteOverlay extends StatelessWidget {
  const _HoverFavoriteOverlay({
    required this.isFavorite,
    required this.alwaysVisible,
    required this.onFavorite,
  });

  final bool isFavorite;
  final bool alwaysVisible;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final hovered = LumaFocusMark.hoveredOf(context);
    if (!alwaysVisible && !hovered && !isFavorite) {
      return const SizedBox.shrink();
    }
    return Positioned(
      right: LumaSpacing.xxs,
      top: LumaSpacing.xxs,
      child: LumaFavoriteButton(
        isFavorite: isFavorite,
        onPressed: onFavorite,
        overlay: true,
      ),
    );
  }
}

class _TvCardArtwork extends StatelessWidget {
  const _TvCardArtwork({
    required this.television,
    required this.borderRadius,
    required this.clipChild,
    required this.child,
  });

  final bool television;
  final BorderRadius borderRadius;
  final bool clipChild;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (television) {
      return TvArtworkFocus(borderRadius: borderRadius, child: child);
    }
    return LumaCoverLift(
      borderRadius: borderRadius,
      child: clipChild
          ? ClipRRect(borderRadius: borderRadius, child: child)
          : child,
    );
  }
}
