// 首页横向内容分区集合：包含通用视频横滑货架（保留 TV 焦点货架分支）、
// 2:3 影视作品货架、自然比例照片胶片带以及按品类切换的「我的收藏」分区。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../data/models/media_item.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/interaction/luma_focusable_surface.dart';
import '../../../shared/interaction/tv_focus_collection.dart';
import '../../../shared/layout/section_header.dart';
import '../../../shared/media/authenticated_media_image.dart';
import '../../../shared/media/luma_favorite_button.dart';
import '../../../shared/media/media_actions.dart';
import '../../../shared/media/media_artwork.dart';
import '../../../shared/media/media_card.dart';
import '../../../shared/media/tv_media_grid.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../catalog/widgets/catalog_card.dart';
import 'home_layout.dart';

/// 显示可触控横滑的媒体货架，并在宽屏提供键盘与圆形翻页按钮；TV 端继续沿用逐项焦点货架。
class HorizontalMediaSection extends StatefulWidget {
  /// 创建横向媒体货架；[showHeader] 为 false 时仅渲染滚动列表（供外层统一管理标题栏）。
  const HorizontalMediaSection({
    super.key,
    required this.title,
    this.subtitle,
    required this.heroPrefix,
    required this.items,
    required this.onOpenMedia,
    required this.onFavorite,
    this.seeAllLabel = '全部',
    this.onSeeAll,
    this.trailing,
    this.showHeader = true,
  });

  final String title;
  final String? subtitle;
  final String heroPrefix;
  final List<MediaItem> items;
  final MediaOpenCallback onOpenMedia;
  final ValueChanged<MediaItem> onFavorite;
  final String seeAllLabel;
  final VoidCallback? onSeeAll;
  final Widget? trailing;
  final bool showHeader;

  @override
  State<HorizontalMediaSection> createState() => _HorizontalMediaSectionState();
}

class _HorizontalMediaSectionState extends State<HorizontalMediaSection> {
  final _scroll = ScrollController();
  bool _canScrollBack = false;
  bool _canScrollForward = false;
  TvListReveal? _tvReveal;
  List<String>? _tvItemIds;
  Map<String, int> _tvItemIndices = const {};

  @override
  void didUpdateWidget(covariant HorizontalMediaSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.items, widget.items)) _tvItemIds = null;
    if (oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollActions());
    }
  }

  // 集合以列表同一性判断数据变化；跨重建复用 id 表避免误取消移动交接。
  List<String> get _tvIds {
    var ids = _tvItemIds;
    if (ids == null) {
      ids = [for (final item in widget.items) item.id];
      _tvItemIds = ids;
      _tvItemIndices = {
        for (var index = 0; index < ids.length; index++) ids[index]: index,
      };
    }
    return ids;
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncScrollActions);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollActions());
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_syncScrollActions)
      ..dispose();
    super.dispose();
  }

  void _syncScrollActions() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final back = position.pixels > position.minScrollExtent + 1;
    final forward = position.pixels < position.maxScrollExtent - 1;
    if (back == _canScrollBack && forward == _canScrollForward) return;
    setState(() {
      _canScrollBack = back;
      _canScrollForward = forward;
    });
  }

  /// 按当前可视宽度翻动货架，并限制在滚动边界内。
  void _scrollBy(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target =
        position.pixels + position.viewportDimension * 0.72 * direction;
    _scroll.animateTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: LumaMotion.forContext(context, LumaMotion.normal),
      curve: Curves.easeOutQuart,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    // TV：删除整排左右快捷键与翻页箭头，改为逐项焦点货架。
    if (AppScope.of(context).deviceProfile.isTelevision) {
      return _buildTvShelf(context);
    }
    final detailsHeight = MediaCard.textDetailsHeight(context, titleLines: 1);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final inset = LumaPageMetrics.sideInset(width);
        final wide = width >= LumaLayout.navigationRailBreakpoint;
        // 宽屏卡片与下方网格同列宽；手机保持固定卡宽，露出下一张提示可横滑。
        final cardWidth = wide
            ? HomeLayout.shelfCardWidth(HomeLayout.contentWidth(width))
            : LumaLayout.horizontalCardWidth;
        // 只有内容放不下时才显示宽屏翻页圆钮。
        final pageable = _canScrollBack || _canScrollForward;
        final pagingButtons = wide && pageable
            ? _ShelfPagingControls(
                canBack: _canScrollBack,
                canForward: _canScrollForward,
                onBack: () => _scrollBy(-1),
                onForward: () => _scrollBy(1),
              )
            : null;
        final shelf = CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _scrollBy(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _scrollBy(1),
          },
          child: SizedBox(
            height: MediaCard.heightForWidth(
              cardWidth,
              detailsHeight: detailsHeight,
            ),
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _syncScrollActions(),
                );
                return false;
              },
              child: ListView.separated(
                controller: _scroll,
                padding: EdgeInsets.symmetric(horizontal: inset),
                scrollDirection: Axis.horizontal,
                itemCount: widget.items.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: LumaSpacing.md),
                itemBuilder: (context, index) {
                  final item = widget.items[index];
                  final heroTag = item.type == MediaType.video
                      ? null
                      : '${widget.heroPrefix}-${item.id}';
                  return SizedBox(
                    width: cardWidth,
                    child: MediaCard(
                      item: item,
                      compact: true,
                      heroTag: heroTag,
                      onTap: () => widget.onOpenMedia(item, heroTag: heroTag),
                      onFavorite: () => widget.onFavorite(item),
                    ),
                  );
                },
              ),
            ),
          ),
        );

        if (!widget.showHeader) return shelf;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: LumaSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: LumaSection(
                  title: widget.title,
                  subtitle: widget.subtitle,
                  seeAllLabel: widget.seeAllLabel,
                  onSeeAll: widget.onSeeAll,
                  trailing: widget.trailing ?? pagingButtons,
                ),
              ),
              const SizedBox(height: LumaSpacing.sm),
              shelf,
            ],
          ),
        );
      },
    );
  }

  /// TV 货架：更大横版卡、逐项 D-pad 焦点；首卡向左越界交给
  /// 默认遍历进入左导航，收藏改由详情可见按钮操作。
  Widget _buildTvShelf(BuildContext context) {
    const cardWidth = LumaTvLayout.landscapeCardMinWidth;
    const spacing = LumaTvLayout.cardSpacing;
    final reveal = _tvReveal ??= TvListReveal.linear(
      controller: _scroll,
      stepExtent: cardWidth + spacing,
    );
    return Padding(
      padding: const EdgeInsets.only(
        top: LumaSpacing.xs,
        bottom: LumaSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: LumaLayout.pagePaddingH,
            ),
            child: SectionHeader(title: widget.title),
          ),
          const SizedBox(height: LumaSpacing.md),
          TvFocusCollection(
            itemIds: _tvIds,
            axis: Axis.horizontal,
            columns: 1,
            revealIndex: reveal.revealIndex,
            child: SizedBox(
              height:
                  cardWidth / (16 / 9) +
                  MediaCard.textDetailsHeight(context, titleLines: 1),
              child: ListView.separated(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: LumaLayout.pagePaddingH,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: widget.items.length,
                findItemIndexCallback: (key) =>
                    key is ValueKey<String> ? _tvItemIndices[key.value] : null,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: LumaTvLayout.cardSpacing),
                itemBuilder: (context, index) {
                  final item = widget.items[index];
                  return SizedBox(
                    key: ValueKey(item.id),
                    width: cardWidth,
                    child: MediaCard(
                      item: item,
                      compact: true,
                      focusId: item.id,
                      focusBorderWidth: LumaTvLayout.focusStroke,
                      onTap: () => widget.onOpenMedia(item),
                      onFocusChange: (focused) {
                        if (focused) reveal.track(index);
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 首页 2:3 影视海报横向货架，用于「最近加入影视」与「我的收藏 -> 影视」。
class CatalogHorizontalSection extends StatefulWidget {
  /// 创建 2:3 影视海报货架；通过 [heroScope] 隔离不同货架的海报共享标签避免冲突。
  const CatalogHorizontalSection({
    super.key,
    required this.items,
    required this.heroScope,
    required this.onOpenCatalog,
    this.title = '最近加入影视',
    this.seeAllLabel = '全部',
    this.onSeeAll,
    this.showHeader = true,
  });

  final List<CatalogItem> items;
  final String heroScope;
  final CatalogOpenCallback onOpenCatalog;
  final String title;
  final String seeAllLabel;
  final VoidCallback? onSeeAll;
  final bool showHeader;

  @override
  State<CatalogHorizontalSection> createState() =>
      _CatalogHorizontalSectionState();
}

class _CatalogHorizontalSectionState extends State<CatalogHorizontalSection> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollBy(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target =
        position.pixels + position.viewportDimension * 0.72 * direction;
    _scroll.animateTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: LumaMotion.forContext(context, LumaMotion.normal),
      curve: Curves.easeOutQuart,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final detailsHeight = CatalogCard.textDetailsHeight(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final inset = LumaPageMetrics.sideInset(width);
        final cardWidth = HomeLayout.posterCardWidth(width);
        final shelf = CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _scrollBy(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _scrollBy(1),
          },
          child: SizedBox(
            height: cardWidth * 1.5 + detailsHeight,
            child: ListView.separated(
              controller: _scroll,
              padding: EdgeInsets.symmetric(horizontal: inset),
              scrollDirection: Axis.horizontal,
              itemCount: widget.items.length,
              separatorBuilder: (_, _) => const SizedBox(width: LumaSpacing.md),
              itemBuilder: (context, index) {
                final item = widget.items[index];
                final heroTag = CatalogCard.heroTagFor(
                  item,
                  scope: widget.heroScope,
                );
                return SizedBox(
                  width: cardWidth,
                  child: CatalogCard(
                    key: ValueKey('${widget.heroScope}-${item.id}'),
                    item: item,
                    heroTag: heroTag,
                    onTap: () => widget.onOpenCatalog(item, heroTag: heroTag),
                  ),
                );
              },
            ),
          ),
        );

        if (!widget.showHeader) return shelf;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: LumaSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: LumaSection(
                  title: widget.title,
                  seeAllLabel: widget.seeAllLabel,
                  onSeeAll: widget.onSeeAll,
                ),
              ),
              const SizedBox(height: LumaSpacing.sm),
              shelf,
            ],
          ),
        );
      },
    );
  }
}

/// 首页自然比例照片横向胶片带：统一 156dp 高度，单张按 clamped 比例计算宽度，
/// 点击直达全屏照片画廊。
class PhotoFilmstripSection extends StatefulWidget {
  /// 创建自然比例照片胶片带；[heroPrefix] 用于隔离最近照片与收藏照片的 Hero 标签。
  const PhotoFilmstripSection({
    super.key,
    required this.items,
    required this.heroPrefix,
    required this.onOpenPhoto,
    this.onFavorite,
    this.title = '最近照片',
    this.seeAllLabel = '全部',
    this.onSeeAll,
    this.showHeader = true,
  });

  /// 胶片带统一高度，保证横竖照片在同一行视觉齐整且不拉伸裁切。
  static const stripHeight = 156.0;

  /// 根据照片原比例计算在胶片带中的显示宽度，限制在 0.65–1.8 区间避免过窄或过长。
  static double tileWidthFor(MediaItem item) {
    final raw = item.aspectRatio > 0.05 ? item.aspectRatio : 1.0;
    return stripHeight * raw.clamp(0.65, 1.8);
  }

  final List<MediaItem> items;
  final String heroPrefix;
  final MediaOpenCallback onOpenPhoto;
  final ValueChanged<MediaItem>? onFavorite;
  final String title;
  final String seeAllLabel;
  final VoidCallback? onSeeAll;
  final bool showHeader;

  @override
  State<PhotoFilmstripSection> createState() => _PhotoFilmstripSectionState();
}

class _PhotoFilmstripSectionState extends State<PhotoFilmstripSection> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollBy(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target =
        position.pixels + position.viewportDimension * 0.72 * direction;
    _scroll.animateTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: LumaMotion.forContext(context, LumaMotion.normal),
      curve: Curves.easeOutQuart,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = LumaPageMetrics.sideInset(constraints.maxWidth);
        final strip = CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _scrollBy(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _scrollBy(1),
          },
          child: SizedBox(
            height: PhotoFilmstripSection.stripHeight,
            child: ListView.separated(
              controller: _scroll,
              padding: EdgeInsets.symmetric(horizontal: inset),
              scrollDirection: Axis.horizontal,
              itemCount: widget.items.length,
              separatorBuilder: (_, _) => const SizedBox(width: LumaSpacing.xs),
              itemBuilder: (context, index) {
                final item = widget.items[index];
                final heroTag = '${widget.heroPrefix}-${item.id}';
                return _PhotoFilmstripTile(
                  key: ValueKey(heroTag),
                  item: item,
                  width: PhotoFilmstripSection.tileWidthFor(item),
                  height: PhotoFilmstripSection.stripHeight,
                  heroTag: heroTag,
                  onTap: () => widget.onOpenPhoto(item, heroTag: heroTag),
                  onFavorite: widget.onFavorite == null
                      ? null
                      : () => widget.onFavorite!(item),
                );
              },
            ),
          ),
        );

        if (!widget.showHeader) return strip;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: LumaSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: LumaSection(
                  title: widget.title,
                  seeAllLabel: widget.seeAllLabel,
                  onSeeAll: widget.onSeeAll,
                ),
              ),
              const SizedBox(height: LumaSpacing.sm),
              strip,
            ],
          ),
        );
      },
    );
  }
}

/// 首页「我的收藏」统一分区：同时存在多类收藏时在标题栏右侧以紧凑胶囊切换品类，
/// 避免 2:3 海报、16:9 视频与自然比例照片混排在同一条货架中造成行高错乱。
class HomeFavoritesSection extends StatefulWidget {
  /// 创建按品类切换的首页收藏分区；全部品类为空时不占布局。
  const HomeFavoritesSection({
    super.key,
    required this.favoriteCatalog,
    required this.favoriteVideos,
    required this.favoritePhotos,
    required this.onOpenCatalog,
    required this.onOpenVideo,
    required this.onOpenPhoto,
    required this.onFavoriteMedia,
  });

  final List<CatalogItem> favoriteCatalog;
  final List<MediaItem> favoriteVideos;
  final List<MediaItem> favoritePhotos;
  final CatalogOpenCallback onOpenCatalog;
  final MediaOpenCallback onOpenVideo;
  final void Function(List<MediaItem> photos, MediaItem item, {String? heroTag})
  onOpenPhoto;
  final ValueChanged<MediaItem> onFavoriteMedia;

  @override
  State<HomeFavoritesSection> createState() => _HomeFavoritesSectionState();
}

enum _FavoriteCategory {
  catalog('影视'),
  videos('视频'),
  photos('照片');

  const _FavoriteCategory(this.label);
  final String label;
}

class _HomeFavoritesSectionState extends State<HomeFavoritesSection> {
  _FavoriteCategory? _selected;

  @override
  Widget build(BuildContext context) {
    final available = <_FavoriteCategory>[
      if (widget.favoriteCatalog.isNotEmpty) _FavoriteCategory.catalog,
      if (widget.favoriteVideos.isNotEmpty) _FavoriteCategory.videos,
      if (widget.favoritePhotos.isNotEmpty) _FavoriteCategory.photos,
    ];
    if (available.isEmpty) return const SizedBox.shrink();
    final active = available.contains(_selected) ? _selected! : available.first;

    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = LumaPageMetrics.sideInset(constraints.maxWidth);
        final contentWidth = LumaPageMetrics.contentWidth(constraints.maxWidth);
        final showPills = available.length > 1;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final estimatedPillsWidth =
            available.length * 56.0 * scale +
            (available.length - 1) * LumaSpacing.xs;
        final estimatedTitleWidth = 84.0 * scale;
        final pillsInline =
            showPills &&
            contentWidth >=
                estimatedTitleWidth + LumaSpacing.sm + estimatedPillsWidth;

        final pillWidgets = [
          for (final category in available)
            LumaPill(
              key: ValueKey('home-fav-pill-${category.name}'),
              label: category.label,
              selected: category == active,
              onTap: () => setState(() => _selected = category),
            ),
        ];

        return Padding(
          key: const ValueKey('home-favorites-section'),
          padding: const EdgeInsets.symmetric(vertical: LumaSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: LumaSection(
                  title: '我的收藏',
                  trailing: pillsInline
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < pillWidgets.length; i++) ...[
                              if (i > 0) const SizedBox(width: LumaSpacing.xs),
                              pillWidgets[i],
                            ],
                          ],
                        )
                      : null,
                ),
              ),
              if (showPills && !pillsInline)
                Padding(
                  padding: EdgeInsets.fromLTRB(inset, LumaSpacing.xs, inset, 0),
                  child: Wrap(
                    spacing: LumaSpacing.xs,
                    runSpacing: LumaSpacing.xxs,
                    children: pillWidgets,
                  ),
                ),
              const SizedBox(height: LumaSpacing.sm),
              switch (active) {
                _FavoriteCategory.catalog => CatalogHorizontalSection(
                  items: widget.favoriteCatalog,
                  heroScope: 'home-favorite',
                  onOpenCatalog: widget.onOpenCatalog,
                  showHeader: false,
                ),
                _FavoriteCategory.videos => HorizontalMediaSection(
                  title: '我的收藏',
                  heroPrefix: 'favorites',
                  items: widget.favoriteVideos,
                  onOpenMedia: widget.onOpenVideo,
                  onFavorite: widget.onFavoriteMedia,
                  showHeader: false,
                ),
                _FavoriteCategory.photos => PhotoFilmstripSection(
                  items: widget.favoritePhotos,
                  heroPrefix: 'home-fav-photo',
                  onOpenPhoto: (item, {heroTag}) => widget.onOpenPhoto(
                    widget.favoritePhotos,
                    item,
                    heroTag: heroTag,
                  ),
                  onFavorite: widget.onFavoriteMedia,
                  showHeader: false,
                ),
              },
            ],
          ),
        );
      },
    );
  }
}

class _ShelfPagingControls extends StatelessWidget {
  const _ShelfPagingControls({
    required this.canBack,
    required this.canForward,
    required this.onBack,
    required this.onForward,
  });

  final bool canBack;
  final bool canForward;
  final VoidCallback onBack;
  final VoidCallback onForward;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LumaIconButton(
          size: 36,
          variant: LumaIconButtonVariant.surface,
          icon: Icons.chevron_left_rounded,
          tooltip: '向左翻页',
          onPressed: canBack ? onBack : null,
        ),
        const SizedBox(width: LumaSpacing.xxs),
        LumaIconButton(
          size: 36,
          variant: LumaIconButtonVariant.surface,
          icon: Icons.chevron_right_rounded,
          tooltip: '向右翻页',
          onPressed: canForward ? onForward : null,
        ),
      ],
    );
  }
}

class _PhotoFilmstripTile extends StatelessWidget {
  const _PhotoFilmstripTile({
    super.key,
    required this.item,
    required this.width,
    required this.height,
    required this.heroTag,
    required this.onTap,
    this.onFavorite,
  });

  final MediaItem item;
  final double width;
  final double height;
  final String heroTag;
  final VoidCallback onTap;
  final VoidCallback? onFavorite;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final radius = BorderRadius.circular(LumaRadii.photo);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (width * dpr).round().clamp(1, 640);
    final cacheHeight = (height * dpr).round().clamp(1, 640);
    final placeholder = ColoredBox(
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
    final image = item.thumbnailUrl.isNotEmpty
        ? AuthenticatedMediaImage(
            path: item.thumbnailUrl,
            fit: BoxFit.cover,
            fallback: placeholder,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            resizePolicy: ResizeImagePolicy.fit,
          )
        : placeholder;

    return SizedBox(
      width: width,
      height: height,
      child: LumaFocusableSurface(
        label: item.title,
        onActivate: onTap,
        borderRadius: radius,
        paintHoverFill: false,
        child: LumaCoverLift(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Hero(
                tag: heroTag,
                flightShuttleBuilder: MediaArtwork.preserveSourceHeroFlight,
                child: ClipRRect(
                  borderRadius: radius,
                  child: Material(type: MaterialType.transparency, child: image),
                ),
              ),
              if (onFavorite != null)
                _PhotoFavoriteOverlay(
                  isFavorite: item.isFavorite,
                  onFavorite: onFavorite!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoFavoriteOverlay extends StatelessWidget {
  const _PhotoFavoriteOverlay({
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
