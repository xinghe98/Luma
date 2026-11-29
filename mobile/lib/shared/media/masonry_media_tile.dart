// 照片瀑布流瓷砖：保持原始比例与 6dp 柔和圆角，常态纯画面无角标遮挡，
// 仅桌面悬停或选择态/已收藏时轻显操作反馈，确保单层 ClipRRect 裁剪。
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/models/media_item.dart';
import '../interaction/luma_focusable_surface.dart';
import 'authenticated_media_image.dart';
import 'luma_favorite_button.dart';
import 'media_selection_marker.dart';

/// 瀑布流瓷砖：仅封面与按需覆盖控件，无标题或元数据条。
class MasonryMediaTile extends StatelessWidget {
  const MasonryMediaTile({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapDown,
    this.onFavorite,
    this.onToggleSelect,
    this.heroTag,
    this.selectionMode = false,
    this.selected = false,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// 桌面右键回调，便于弹出轻量操作菜单。
  final GestureTapDownCallback? onSecondaryTapDown;
  final VoidCallback? onFavorite;

  /// 桌面悬停时点击左上角勾选圈直接切换选中态。
  final VoidCallback? onToggleSelect;
  final String? heroTag;

  /// 照片库批量选择态：左上角渲染勾选标记；默认关闭。
  final bool selectionMode;

  /// 当前项是否已选中；仅在 [selectionMode] 为 true 时生效。
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final rawRatio = item.aspectRatio > 0.05 ? item.aspectRatio : 1.0;
        final ratio = rawRatio.clamp(0.25, 4.0);
        final height = width / ratio;
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final cacheWidth = (width * dpr).round().clamp(1, 640);
        final cacheHeight = (height * dpr).round().clamp(1, 1280);
        final placeholder = _MasonryPlaceholder(item: item);
        final radius = BorderRadius.circular(LumaRadii.photo);

        Widget tile = LumaFocusableSurface(
          label: item.title,
          onActivate: onTap,
          onLongPress: onLongPress,
          borderRadius: radius,
          paintHoverFill: false,
          child: LumaCoverLift(
            borderRadius: radius,
            child: SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _tileImage(
                    placeholder: placeholder,
                    radius: radius,
                    cacheWidth: cacheWidth,
                    cacheHeight: cacheHeight,
                  ),
                  if (onFavorite != null)
                    _TileFavoriteOverlay(
                      isFavorite: item.isFavorite,
                      onFavorite: onFavorite!,
                    ),
                  if (selectionMode || onToggleSelect != null)
                    _TileSelectionOverlay(
                      selectionMode: selectionMode,
                      selected: selected,
                      onToggleSelect: onToggleSelect,
                    ),
                ],
              ),
            ),
          ),
        );
        if (onSecondaryTapDown != null) {
          tile = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onSecondaryTapDown: onSecondaryTapDown,
            child: tile,
          );
        }
        return tile;
      },
    );
  }

  /// 仅对封面图片执行单层圆角裁剪；覆盖角标自带内距不贴角，避免嵌套 ClipRRect。
  Widget _tileImage({
    required Widget placeholder,
    required BorderRadius radius,
    required int cacheWidth,
    required int cacheHeight,
  }) {
    final image = item.thumbnailUrl.isNotEmpty
        ? AuthenticatedMediaImage(
            path: item.thumbnailUrl,
            fit: BoxFit.cover,
            fallback: placeholder,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            // 照片的 EXIF 方向或探测尺寸可能与最终解码方向不同；仅将宽高作为等比解码上限。
            resizePolicy: ResizeImagePolicy.fit,
          )
        : placeholder;
    if (heroTag == null) {
      return ClipRRect(borderRadius: radius, child: image);
    }
    return Hero(
      tag: heroTag!,
      child: ClipRRect(
        borderRadius: radius,
        child: Material(type: MaterialType.transparency, child: image),
      ),
    );
  }
}

class _TileFavoriteOverlay extends StatelessWidget {
  const _TileFavoriteOverlay({
    required this.isFavorite,
    required this.onFavorite,
  });

  final bool isFavorite;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final hovered = LumaFocusMark.hoveredOf(context);
    if (!hovered && !isFavorite) return const SizedBox.shrink();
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

class _TileSelectionOverlay extends StatelessWidget {
  const _TileSelectionOverlay({
    required this.selectionMode,
    required this.selected,
    required this.onToggleSelect,
  });

  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelect;

  @override
  Widget build(BuildContext context) {
    final hovered = LumaFocusMark.hoveredOf(context);
    if (!selectionMode && !hovered) return const SizedBox.shrink();
    final marker = MediaSelectionMarker(selected: selected);
    return Positioned(
      left: LumaSpacing.xxs,
      top: LumaSpacing.xxs,
      child: !selectionMode && onToggleSelect != null
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggleSelect,
              child: Semantics(
                button: true,
                label: '选择照片',
                child: SizedBox.square(
                  dimension: 36,
                  child: Center(child: marker),
                ),
              ),
            )
          : marker,
    );
  }
}

class _MasonryPlaceholder extends StatelessWidget {
  const _MasonryPlaceholder({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    return ColoredBox(
      color: surfaces.sunken,
      child: Center(
        child: Icon(
          Icons.image_outlined,
          size: 28,
          color: surfaces.muted,
          semanticLabel: item.title,
        ),
      ),
    );
  }
}
