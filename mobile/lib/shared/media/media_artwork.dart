import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/theme.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';
import 'media_badge.dart';
import 'authenticated_media_image.dart';

class MediaArtwork extends StatelessWidget {
  const MediaArtwork({
    super.key,
    required this.item,
    this.borderRadius = LumaRadii.medium,
    this.useCardThumbnail = false,
    this.cacheWidth,
    this.cacheHeight,
    this.fit = BoxFit.cover,
  });

  final MediaItem item;
  final double borderRadius;
  final bool useCardThumbnail;

  /// TV 图片网格使用 contain 统一画框，普通端保持 cover 填充。
  final BoxFit fit;

  /// Hero 两端使用同一解码尺寸，避免飞行结束后因更换 provider 露出占位。
  final int? cacheWidth;
  final int? cacheHeight;

  static const heroThumbnailCacheWidth = 640;
  static const heroThumbnailCacheHeight = 400;

  /// Hero 飞行期间始终使用列表侧卡片子树，避免详情页裁剪比例在返回过渡时变形。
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

  @override
  Widget build(BuildContext context) {
    final television =
        AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
    final imagePath = useCardThumbnail && item.cardThumbnailUrl.isNotEmpty
        ? item.cardThumbnailUrl
        : item.thumbnailUrl;
    final palette = LumaArtworkColors
        .palettes[item.artSeed % LumaArtworkColors.palettes.length];
    final placeholder = _PlaceholderArtwork(item: item, palette: palette);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 真实封面盖住占位；加载中/失败时露出下方占位，避免装饰圆叠在图上。
          if (imagePath.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                final dpr = MediaQuery.devicePixelRatioOf(context);
                final logicalWidth = constraints.maxWidth;
                final logicalHeight = constraints.maxHeight;
                // TV 横版画幅可能裁切服务端缩略图，解码时必须保留原图比例。
                final resolvedCacheWidth =
                    cacheWidth ??
                    (logicalWidth.isFinite && logicalWidth > 0
                        ? (logicalWidth * dpr).round().clamp(1, 640)
                        : null);
                final resolvedCacheHeight =
                    cacheHeight ??
                    (useCardThumbnail &&
                            logicalHeight.isFinite &&
                            logicalHeight > 0
                        ? (logicalHeight * dpr).round().clamp(1, 400)
                        : null);
                return AuthenticatedMediaImage(
                  path: imagePath,
                  fit: fit,
                  fallback: placeholder,
                  cacheWidth: resolvedCacheWidth,
                  cacheHeight: resolvedCacheHeight,
                  resizePolicy: television
                      ? ResizeImagePolicy.fit
                      : ResizeImagePolicy.exact,
                );
              },
            )
          else
            placeholder,
          if (item.isPortrait)
            const Positioned(left: 10, top: 10, child: MediaBadge(label: '竖屏')),
        ],
      ),
    );
  }
}

/// 无缩略图时的渐变占位（含装饰形状）；有图时不应叠在封面上。
class _PlaceholderArtwork extends StatelessWidget {
  const _PlaceholderArtwork({required this.item, required this.palette});

  final MediaItem item;
  final List<Color> palette;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette[0], palette[1]],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -34,
            top: -42,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette[2].withValues(alpha: 0.27),
              ),
            ),
          ),
          Positioned(
            left: item.isPortrait ? 54 : -35,
            bottom: -65,
            child: Transform.rotate(
              angle: -0.25,
              child: Container(
                width: item.isPortrait ? 110 : 210,
                height: 150,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(LumaRadii.badge),
                  border: Border.all(
                    color: LumaColors.onPlayerInk.withValues(alpha: 0.14),
                    width: 2,
                  ),
                  color: palette[0].withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
          Center(
            child: Icon(
              item.type == MediaType.video
                  ? Icons.play_circle_outline_rounded
                  : Icons.image_outlined,
              size: 38,
              color: LumaColors.onPlayerInk.withValues(alpha: 0.69),
            ),
          ),
        ],
      ),
    );
  }
}
