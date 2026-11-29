// 首页「家庭放映室入口」：负责路由参数、控制器生命周期、加载/错误/刷新态与分区编排。
// 普通端展示问候头、继续观看主打卡与分品类货架；TV 端继续走 TvHomeFeature 与既有货架。
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_navigation.dart';
import '../../app/app_route.dart';
import '../../app/app_scope.dart';
import '../../app/controllers/media_controller.dart';
import '../../core/extensions.dart';
import '../../core/theme.dart';
import '../../data/models/api_catalog.dart';
import '../../data/models/media_item.dart';
import '../../shared/media/image_gallery_controller.dart';
import '../../shared/media/media_actions.dart';
import '../../shared/states/empty_state.dart';
import '../../shared/states/error_state.dart';
import '../../shared/states/skeleton.dart';
import '../../shared/ui/luma_ui.dart';
import '../catalog/widgets/catalog_card.dart';
import '../shell/app_destination.dart';
import 'home_controller.dart';
import 'widgets/continue_spotlight.dart';
import 'widgets/home_header.dart';
import 'widgets/horizontal_media_section.dart';
import 'widgets/library_status_banner.dart';
import 'widgets/recent_media_section.dart';
import 'widgets/tv_home_feature.dart';

/// 首页打开照片全屏画廊的回调；预览关闭后由 [HomePage] 统一销毁 [gallery]。
typedef HomePhotoGalleryOpenCallback =
    Future<void> Function(ImageGalleryController gallery, {String? heroTag});

/// 轻影首页：承载继续观看、最近影视、最近照片、个人视频与分类收藏入口。
class HomePage extends StatefulWidget {
  /// 构造首页；[onOpenCatalog] 与 [onOpenPhotoGallery] 可选，未提供时回退至默认路由导航。
  const HomePage({
    super.key,
    required this.onOpenMedia,
    required this.onOpenSearch,
    this.onOpenCatalog,
    this.onOpenPhotoGallery,
  });

  final MediaOpenCallback onOpenMedia;
  final VoidCallback onOpenSearch;
  final CatalogOpenCallback? onOpenCatalog;
  final HomePhotoGalleryOpenCallback? onOpenPhotoGallery;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with AutomaticKeepAliveClientMixin<HomePage> {
  HomeController? _controller;
  final _scroll = ScrollController();
  int? _prewarmEpoch;
  bool _prewarmSchedulePending = false;
  bool _galleryPreviewActive = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final dependencies = AppScope.of(context);
    final isTelevision = dependencies.deviceProfile.isTelevision;
    _controller = HomeController(
      dependencies.media,
      catalog: isTelevision ? null : dependencies.catalog,
      prewarmer: isTelevision ? null : dependencies.mediaBranchPrewarmer,
    );
    if (!isTelevision) {
      _controller!.ensureCatalogLoaded();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = _controller!;
    final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
    final surfaces = context.lumaSurfaces;
    return Scaffold(
      backgroundColor: isTelevision ? null : surfaces.canvas,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (isTelevision) {
              return _buildScrollView(
                context,
                isTelevision: true,
                wide: true,
                sideInset: LumaLayout.pagePaddingH,
              );
            }
            return LayoutBuilder(
              builder: (context, constraints) {
                final wide =
                    constraints.maxWidth >= LumaLayout.navigationRailBreakpoint;
                final sideInset = LumaPageMetrics.sideInset(
                  constraints.maxWidth,
                );
                return RefreshIndicator(
                  color: surfaces.accent,
                  backgroundColor: surfaces.raised,
                  onRefresh: controller.refresh,
                  child: _buildScrollView(
                    context,
                    isTelevision: false,
                    wide: wide,
                    sideInset: sideInset,
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildScrollView(
    BuildContext context, {
    required bool isTelevision,
    required bool wide,
    required double sideInset,
  }) {
    final controller = _controller!;
    if (controller.media.loadState == LoadState.ready &&
        controller.media.items.isNotEmpty) {
      _scheduleBranchPrewarm();
    }
    final continuing = controller.continuing;
    final recent = controller.recent;
    final recentCatalog = controller.recentCatalog;
    final recentPersonalVideos = controller.recentPersonalVideos;
    final recentPhotos = controller.recentPhotos;
    final hasAnyContent =
        controller.media.items.isNotEmpty ||
        (!isTelevision && recentCatalog.isNotEmpty);
    final featured = continuing.firstOrNull ?? recent.firstOrNull;
    final spotlightUpNext = wide
        ? continuing.skip(1).take(3).toList(growable: false)
        : const <MediaItem>[];
    final remainingContinuing = wide
        ? continuing.skip(4).toList(growable: false)
        : continuing.skip(1).toList(growable: false);
    final extraBannerInset = isTelevision
        ? 0.0
        : math.max(0.0, sideInset - LumaLayout.pagePaddingH);

    return CustomScrollView(
      key: const PageStorageKey('home-scroll'),
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: isTelevision
              ? TvHomeFeature(
                  item: featured,
                  onOpen: () {
                    if (featured != null) widget.onOpenMedia(featured);
                  },
                  onRefresh: controller.media.refresh,
                )
              : HomeTopBar(
                  onOpenSearch: widget.onOpenSearch,
                  onScrollToTop: _scrollToTop,
                ),
        ),
        const SliverToBoxAdapter(child: LibraryStatusBanner()),
        if (controller.media.loadState == LoadState.loading && !hasAnyContent)
          const SliverToBoxAdapter(child: HomeFeedSkeleton())
        else if (controller.media.loadState == LoadState.error &&
            !hasAnyContent)
          SliverFillRemaining(
            hasScrollBody: false,
            child: ErrorState(onRetry: controller.media.load),
          )
        else if (!hasAnyContent)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              title: '媒体库还没有内容',
              message: '等待服务器扫描完成，或前往设置手动开始扫描。',
              icon: Icons.video_library_outlined,
              action: LumaButton(
                label: '查看扫描状态',
                variant: LumaButtonVariant.secondary,
                onPressed: () => _goToDestination(AppDestination.settings),
              ),
            ),
          )
        else ...[
          if (controller.media.loadState == LoadState.error)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: extraBannerInset),
                child: ErrorState(
                  compact: true,
                  title: '首页刷新失败',
                  message: '当前仍显示上次成功加载的内容。',
                  retryLabel: '重试刷新',
                  onRetry: isTelevision
                      ? controller.media.refresh
                      : controller.refresh,
                ),
              ),
            ),
          if (controller.media.loadState == LoadState.loading)
            SliverToBoxAdapter(
              child: _InlineRefreshIndicator(sideInset: sideInset),
            ),
          if (isTelevision) ...[
            if (continuing.isNotEmpty)
              SliverToBoxAdapter(
                child: HorizontalMediaSection(
                  title: '继续观看',
                  heroPrefix: 'continue',
                  items: continuing.take(8).toList(growable: false),
                  onOpenMedia: widget.onOpenMedia,
                  onFavorite: _toggleFavorite,
                ),
              ),
            SliverToBoxAdapter(
              child: RecentMediaSection(
                items: recent,
                onOpenMedia: widget.onOpenMedia,
                onFavorite: _toggleFavorite,
              ),
            ),
            SliverToBoxAdapter(
              child: HorizontalMediaSection(
                title: '收藏',
                heroPrefix: 'favorites',
                items: controller.favorites,
                onOpenMedia: widget.onOpenMedia,
                onFavorite: _toggleFavorite,
              ),
            ),
          ] else ...[
            if (continuing.isNotEmpty)
              SliverToBoxAdapter(
                child: ContinueSpotlight(
                  item: continuing.first,
                  upNext: spotlightUpNext,
                  onOpen: widget.onOpenMedia,
                ),
              ),
            if (remainingContinuing.isNotEmpty)
              SliverToBoxAdapter(
                child: HorizontalMediaSection(
                  title: '继续观看',
                  heroPrefix: 'continue',
                  items: remainingContinuing,
                  onOpenMedia: widget.onOpenMedia,
                  onFavorite: _toggleFavorite,
                ),
              ),
            if (recentCatalog.isNotEmpty)
              SliverToBoxAdapter(
                child: CatalogHorizontalSection(
                  title: '最近加入影视',
                  heroScope: 'home-recent',
                  items: recentCatalog,
                  onOpenCatalog: _openCatalog,
                  onSeeAll: () => _goToDestination(AppDestination.videos),
                ),
              ),
            if (recentPhotos.isNotEmpty)
              SliverToBoxAdapter(
                child: PhotoFilmstripSection(
                  title: '最近照片',
                  heroPrefix: 'home-photo',
                  items: recentPhotos,
                  onOpenPhoto: (item, {heroTag}) =>
                      _openPhotoGallery(recentPhotos, item, heroTag: heroTag),
                  onFavorite: _toggleFavorite,
                  onSeeAll: () => _goToDestination(AppDestination.photos),
                ),
              ),
            if (recentPersonalVideos.isNotEmpty)
              SliverToBoxAdapter(
                child: RecentMediaSection(
                  title: recentCatalog.isNotEmpty ? '个人视频' : '最近加入',
                  items: recentPersonalVideos,
                  onOpenMedia: widget.onOpenMedia,
                  onFavorite: _toggleFavorite,
                  onSeeAll: recentCatalog.isNotEmpty
                      ? () => _openPersonalVideos(recentPersonalVideos)
                      : null,
                ),
              ),
            SliverToBoxAdapter(
              child: HomeFavoritesSection(
                favoriteCatalog: controller.favoriteCatalog,
                favoriteVideos: controller.favoriteVideos,
                favoritePhotos: controller.favoritePhotos,
                onOpenCatalog: _openCatalog,
                onOpenVideo: widget.onOpenMedia,
                onOpenPhoto: _openPhotoGallery,
                onFavoriteMedia: _toggleFavorite,
              ),
            ),
          ],
          const SliverToBoxAdapter(
            child: SizedBox(height: LumaLayout.pagePaddingBottom),
          ),
        ],
      ],
    );
  }

  void _toggleFavorite(MediaItem item) =>
      context.toggleFavoriteWithFeedback(_controller!.media, item);

  void _openCatalog(CatalogItem item, {String? heroTag}) {
    final override = widget.onOpenCatalog;
    if (override != null) {
      override(item, heroTag: heroTag);
      return;
    }
    context.openCatalogDetails(item, heroTag: heroTag);
  }

  /// 基于当前照片条建立全屏预览画廊会话；预览关闭后释放会话防止泄漏。
  void _openPhotoGallery(
    List<MediaItem> photos,
    MediaItem item, {
    String? heroTag,
  }) {
    if (_galleryPreviewActive || photos.isEmpty) return;
    final gallery = ImageGalleryController(
      items: photos,
      initialId: item.id,
      isRemoved: AppScope.of(context).media.isDeleted,
    );
    _galleryPreviewActive = true;
    final override = widget.onOpenPhotoGallery;
    final session = override != null
        ? override(gallery, heroTag: heroTag)
        : context.openImagePreview(item, heroTag: heroTag, gallery: gallery);
    unawaited(
      session.whenComplete(() {
        gallery.dispose();
        _galleryPreviewActive = false;
      }),
    );
  }

  void _goToDestination(AppDestination destination) {
    if (GoRouter.maybeOf(context) != null) {
      context.goToDestination(destination);
    }
  }

  void _openPersonalVideos(List<MediaItem> items) {
    if (GoRouter.maybeOf(context) != null) {
      context.pushNamed(AppRoute.personalVideos, extra: items);
    }
  }

  void _scrollToTop() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    _scroll.jumpTo(0);
  }

  /// 首页内容稳定后把媒体分支预热排入空闲队列，同一服务器会话只安排一次。
  void _scheduleBranchPrewarm() {
    if (_prewarmSchedulePending) return;
    final dependencies = AppScope.of(context);
    final epoch = dependencies.apiSession.epoch;
    if (_prewarmEpoch == epoch || dependencies.apiSession.origin.isEmpty) {
      return;
    }
    _prewarmSchedulePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _prewarmSchedulePending = false;
      if (!mounted || dependencies.apiSession.epoch != epoch) return;
      _prewarmEpoch = epoch;
      dependencies.mediaBranchPrewarmer.schedule(context);
    });
  }
}

/// 保留旧内容时的轻柔行内刷新微指示，取代硬直顶部进度条。
class _InlineRefreshIndicator extends StatelessWidget {
  const _InlineRefreshIndicator({required this.sideInset});

  final double sideInset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        sideInset,
        LumaSpacing.xs,
        sideInset,
        LumaSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: surfaces.accent,
            ),
          ),
          const SizedBox(width: LumaSpacing.xs),
          Text(
            '正在更新首页内容…',
            style: theme.textTheme.bodySmall?.copyWith(color: surfaces.muted),
          ),
        ],
      ),
    );
  }
}
