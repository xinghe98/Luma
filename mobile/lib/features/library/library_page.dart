// 固定类型媒体库页：承载底部「照片」分支与「个人视频」独立页，负责分页控制、筛选排序、
// 照片多选批量删除与全屏画廊会话衔接。普通端照片页将分段与排序整合进 LumaTopBar.large，
// 个人视频页保留返回顶栏与独立筛选栏，TV 端保持 TvLibraryHeader、规则网格与遥控器焦点集合不变。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_scope.dart';
import '../../app/controllers/media_controller.dart';
import '../../app/route_transition.dart';
import '../../core/extensions.dart';
import '../../core/theme.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';
import '../../shared/interaction/tv_focus_collection.dart';
import '../../shared/interaction/tv_key_bindings.dart';
import '../../shared/layout/preserve_covered_scroll.dart';
import '../../shared/layout/tv_content_frame.dart';
import '../../shared/media/image_delete_dialog.dart';
import '../../shared/media/image_gallery_controller.dart';
import '../../shared/media/masonry_media_tile.dart';
import '../../shared/media/media_actions.dart';
import '../../shared/media/responsive_media_grid.dart';
import '../../shared/media/tv_media_grid.dart';
import '../../shared/states/empty_state.dart';
import '../../shared/states/error_state.dart';
import '../../shared/states/skeleton.dart';
import '../../shared/ui/luma_ui.dart';
import '../details/widgets/image_info_sheet.dart';
import '../search/search_request.dart';
import '../shell/app_destination.dart';
import '../shell/shell_entry_gate.dart';
import 'dialogs/library_filter_sheet.dart';
import 'library_controller.dart';
import 'widgets/active_filter_bar.dart';
import 'widgets/library_selection_bar.dart';
import 'widgets/library_sort_button.dart';
import 'widgets/tv_library_header.dart';

/// 照片页打开全屏预览的入口；由页面构建好翻页会话后调用，
/// 返回时预览已完全关闭，页面负责销毁会话。
typedef ImageGalleryOpenCallback =
    Future<void> Function(ImageGalleryController gallery, {String? heroTag});

/// 固定类型的媒体库页：分别承载「照片」分支与「个人视频」独立列表。
class LibraryPage extends StatefulWidget {
  /// 构建固定类型媒体库，并在路由动画结束后按 [pageSize] 启动远程分页。
  const LibraryPage({
    super.key,
    required this.type,
    required this.onOpenMedia,
    required this.onOpenSearch,
    this.fixedLibraryKind,
    this.onLongPressMedia,
    this.onOpenImageGallery,
    this.onUploadImages,
    this.embedded = false,
    this.inShell = false,
    this.title,
    this.initialItems = const [],
    this.pageSize = 48,
  }) : assert(pageSize >= 1 && pageSize <= 100);

  final MediaType type;
  final MediaOpenCallback onOpenMedia;
  final VoidCallback onOpenSearch;
  final String? fixedLibraryKind;
  final String? title;

  /// 上一级列表已加载的条目，会在远程刷新完成前作为此页的稳定首帧数据。
  final List<MediaItem> initialItems;

  /// 单次远程分页条数；进入页面时会等路由动画结束后再请求第一页。
  final int pageSize;

  /// 嵌入其他容器时仅渲染内容与局部筛选栏，避免嵌套页面骨架。
  final bool embedded;

  /// 壳层分支已提供安全边距与大标题导航，根层独立路由（如个人视频）则展示返回栏。
  final bool inShell;

  /// TV 照片长按打开详情等回调；普通端照片长按直接进入批量选择。
  final MediaOpenCallback? onLongPressMedia;

  /// 照片分支专用：传入后点击照片建立翻页会话并交给预览，
  /// 其余媒体类型或未提供时仍走 [onOpenMedia]。
  final ImageGalleryOpenCallback? onOpenImageGallery;

  /// 打开本地照片上传；返回 true 时保留现有网格并刷新上传后的内容。
  final Future<bool> Function()? onUploadImages;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

enum _PhotoContextAction { info, favorite, select, delete }

class _LibraryPageState extends State<LibraryPage>
    with AutomaticKeepAliveClientMixin<LibraryPage> {
  LibraryController? _controller;
  final _scroll = ScrollController();
  List<ModalRoute<dynamic>> _routes = const [];
  bool _entrySettled = false;
  bool _loadMoreCheckScheduled = false;

  bool get _isRouteCurrent => _routes.every((route) => route.isCurrent);

  /// 预览打开期间暂停网格自动补页，分页只由预览翻页驱动。
  bool _galleryPreviewActive = false;
  bool _uploadPageOpen = false;

  /// 照片批量选择状态；仅照片页维护。
  final Set<String> _selectedIds = {};
  bool _selectMode = false;

  /// 删除批次状态：确认后即置 [_deleting]，防重入与误触；
  /// [_deleteStop] 表示用户要求当前项完成后停止剩余批次。
  bool _deleting = false;
  bool _confirmingDelete = false;
  bool _deleteStop = false;
  int _deleteTotal = 0;
  int _deleteDone = 0;
  String? _selectionError;

  /// TV 网格的滚动基准与稳定 id 表；控制器通知后重建。
  TvGridReveal? _tvReveal;
  List<String>? _tvItemIds;

  TvGridReveal get _tvRevealSafe =>
      _tvReveal ??= TvGridReveal(controller: _scroll);

  void _invalidateTvIds() => _tvItemIds = null;

  List<String> get _tvIds {
    var ids = _tvItemIds;
    final items = _controller?.visibleItems() ?? const <MediaItem>[];
    if (ids == null) {
      ids = [for (final item in items) item.id];
      _tvItemIds = ids;
    }
    return ids;
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routes = dependOnAncestorRoutes(context);
    if (_controller != null) return;
    final dependencies = AppScope.of(context);
    final media = dependencies.media;
    final initialItems = widget.initialItems.isNotEmpty
        ? widget.initialItems
        : (widget.type == MediaType.image && widget.fixedLibraryKind == null
              ? dependencies.mediaBranchPrewarmer.photos
              : const <MediaItem>[]);
    final controller = LibraryController(
      fixedType: widget.type,
      fixedLibraryKind: widget.fixedLibraryKind,
      media: media,
      initialItems: initialItems,
      pageSize: widget.pageSize,
    );
    _controller = controller;
    controller.addListener(_scheduleLoadMoreCheck);
    controller.addListener(_invalidateTvIds);
    controller.addListener(_syncSelectionWithVisible);
    final entryGate = _waitForEntrySettle();
    unawaited(controller.ensureLoadedAfter(entryGate));
    unawaited(_restoreScrollCacheAfter(entryGate));
  }

  @override
  void dispose() {
    // 页面销毁时唤醒仍在等待分页落定的预览续页请求。
    if (_gallerySettled != null && !_gallerySettled!.isCompleted) {
      _gallerySettled!.complete();
    }
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _controller
      ?..removeListener(_scheduleLoadMoreCheck)
      ..removeListener(_invalidateTvIds)
      ..removeListener(_syncSelectionWithVisible)
      ..dispose();
    super.dispose();
  }

  /// 筛选或刷新使部分已选照片离开当前可见列表时，同步剔除不可见勾选，避免误删隐藏项。
  void _syncSelectionWithVisible() {
    if (!_selectMode || _deleting || _selectedIds.isEmpty) return;
    final controller = _controller;
    if (controller == null) return;
    final visibleIds = {for (final item in controller.visibleItems()) item.id};
    if (_selectedIds.any((id) => !visibleIds.contains(id))) {
      setState(() {
        _selectedIds.removeWhere((id) => !visibleIds.contains(id));
      });
    }
  }

  void _onScroll() => _maybeLoadMore();

  void _scrollToTop() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    final duration = LumaMotion.forContext(context, LumaMotion.normal);
    if (duration == Duration.zero) {
      _scroll.jumpTo(0);
    } else {
      unawaited(
        _scroll.animateTo(0, duration: duration, curve: LumaMotion.standard),
      );
    }
  }

  /// 内容不足以产生滚动量时（如桌面大窗首屏），滚动监听不会触发，
  /// 需在布局稳定后主动检查是否仍需追加下一页。
  void _scheduleLoadMoreCheck() {
    if (_loadMoreCheckScheduled) return;
    _loadMoreCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreCheckScheduled = false;
      if (!mounted) return;
      _maybeLoadMore();
    });
  }

  void _maybeLoadMore() {
    final controller = _controller;
    // 上层详情或横屏播放器覆盖期间跳过自动补页，避免横屏压缩高度误触发翻页。
    if (!_isRouteCurrent ||
        _galleryPreviewActive ||
        controller == null ||
        !controller.hasMore ||
        controller.isLoadingMore ||
        controller.hasLoadMoreError) {
      return;
    }
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 720) {
      unawaited(controller.loadMore());
    }
  }

  /// 照片点击：基于当前可见顺序建立翻页会话交给预览；
  /// 打开期间暂停自动补页，会话只按预览翻页追加下一页。
  void _openGallery(MediaItem item, {String? heroTag}) {
    if (_galleryPreviewActive) return;
    final openGallery = widget.onOpenImageGallery;
    final controller = _controller;
    if (openGallery == null || controller == null) {
      widget.onOpenMedia(item, heroTag: heroTag);
      return;
    }
    final items = controller.visibleItems();
    assert(items.any((entry) => entry.id == item.id), '点击照片必须来自当前可见列表');
    if (items.isEmpty) {
      widget.onOpenMedia(item, heroTag: heroTag);
      return;
    }
    // 首刷未完成或失败时，保留从预览继续加载、重试的入口。
    final hasMore =
        controller.hasMore ||
        controller.loadState != LoadState.ready ||
        controller.isLoadingMore;
    late final ImageGalleryController gallery;
    gallery = ImageGalleryController(
      items: items,
      initialId: item.id,
      hasMore: hasMore,
      loadMore: () => _loadGalleryPage(controller, gallery),
      // 已确认删除的照片不再借后续分页回到预览会话。
      isRemoved: AppScope.of(context).media.isDeleted,
    );
    _galleryPreviewActive = true;
    openGallery(gallery, heroTag: heroTag).whenComplete(() {
      gallery.dispose();
      if (mounted) {
        _galleryPreviewActive = false;
        // 预览期间被抑制的补页需求在关闭后补一次检查。
        _maybeLoadMore();
      }
    });
  }

  /// 为预览拉取下一页：先把来源已加载但会话未见的条目并入，
  /// 再判断来源是否还有后续页；来源分页失败时抛出错误供预览重试。
  Future<ImageGalleryPage> _loadGalleryPage(
    LibraryController controller,
    ImageGalleryController gallery,
  ) async {
    await _waitForLibrarySettled(controller);
    if (!mounted) {
      return const ImageGalleryPage(items: [], hasMore: false);
    }
    if (controller.loadState == LoadState.error) {
      await controller.refresh();
      if (!mounted) {
        return const ImageGalleryPage(items: [], hasMore: false);
      }
      if (controller.loadState == LoadState.error) {
        throw StateError('照片列表加载失败，请重试');
      }
    }
    // 等待期间来源可能已追加过新页：先并入未见条目，能前进就不再请求。
    var unseen = _unseenItems(controller, gallery);
    if (unseen.isNotEmpty) {
      return ImageGalleryPage(items: unseen, hasMore: controller.hasMore);
    }
    if (!controller.hasMore) {
      return const ImageGalleryPage(items: [], hasMore: false);
    }
    await controller.loadMore();
    if (!mounted) {
      return const ImageGalleryPage(items: [], hasMore: false);
    }
    // LibraryController.loadMore 吞掉异常只更新错误标记，
    // 这里转成明确错误，让预览停留在当前图并允许重试。
    if (controller.hasLoadMoreError) {
      throw StateError('下一页加载失败');
    }
    unseen = _unseenItems(controller, gallery);
    return ImageGalleryPage(items: unseen, hasMore: controller.hasMore);
  }

  List<MediaItem> _unseenItems(
    LibraryController controller,
    ImageGalleryController gallery,
  ) => controller
      .visibleItems()
      .where((item) => !gallery.containsId(item.id))
      .toList(growable: false);

  /// 监听直到来源既不在首刷也不在翻页；页面销毁时通过 [_gallerySettled]
  /// 唤醒等待方直接返回，避免悬挂在不再 notify 的控制器上。
  Completer<void>? _gallerySettled;

  Future<void> _waitForLibrarySettled(LibraryController controller) async {
    while (mounted &&
        (controller.loadState == LoadState.loading ||
            controller.isLoadingMore)) {
      final changed = Completer<void>();
      _gallerySettled = changed;
      void listener() {
        if (!changed.isCompleted) changed.complete();
      }

      controller.addListener(listener);
      try {
        await changed.future;
      } finally {
        controller.removeListener(listener);
        if (identical(_gallerySettled, changed)) _gallerySettled = null;
      }
    }
  }

  /// 构建媒体库内容，并在筛选生效时保留清除筛选入口。
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final media = AppScope.of(context).media;
    final controller = _controller!;
    final isVideo = widget.type == MediaType.video;
    final defaultTitle = widget.title ?? (isVideo ? '视频' : '照片');

    // 只监听库控制器；收藏/进度变更由 LibraryController 选择性转发。
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.visibleItems();
        final loadState = controller.loadState;
        final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
        final showInitialSkeleton =
            loadState == LoadState.loading && items.isEmpty;

        if (isTelevision) {
          return _buildTelevisionPage(
            context,
            controller: controller,
            media: media,
            items: items,
            loadState: loadState,
            isVideo: isVideo,
            title: defaultTitle,
            showInitialSkeleton: showInitialSkeleton,
          );
        }

        final surfaces = context.lumaSurfaces;
        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.maxWidth;
            final sideInset = LumaPageMetrics.sideInset(
              availableWidth,
              maxWidth: LumaLayout.contentMaxWidth,
            );
            final scrollView = _buildStandardScrollView(
              context,
              controller: controller,
              media: media,
              items: items,
              loadState: loadState,
              isVideo: isVideo,
              showInitialSkeleton: showInitialSkeleton,
              sideInset: sideInset,
              surfaces: surfaces,
            );
            final scrollHost = PreserveCoveredScroll(
              controller: _scroll,
              child: RefreshIndicator(
                color: surfaces.accent,
                backgroundColor: surfaces.raised,
                onRefresh: controller.refresh,
                child: scrollView,
              ),
            );
            final contentWidth = LumaPageMetrics.contentWidth(
              availableWidth,
              maxWidth: LumaLayout.contentMaxWidth,
            );
            Widget buildStandaloneFilterBar() => _LibraryFilterBar(
              controller: controller,
              isVideo: isVideo,
              availableWidth: contentWidth,
              padding: EdgeInsets.fromLTRB(
                sideInset,
                LumaSpacing.xxs,
                sideInset,
                LumaSpacing.xs,
              ),
            );

            if (widget.embedded) {
              return LumaPageScope(
                maxWidth: LumaLayout.contentMaxWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    buildStandaloneFilterBar(),
                    Expanded(child: scrollHost),
                  ],
                ),
              );
            }

            final canPop = ModalRoute.of(context)?.canPop ?? false;
            final useDetailBar = !widget.inShell && (isVideo || canPop);
            final embedPhotoFilterInTopBar = !isVideo && !useDetailBar;
            final topActions = _standardTopBarActions(
              context,
              controller: controller,
              isVideo: isVideo,
              availableWidth: availableWidth,
            );
            final topBar = useDetailBar
                ? LumaTopBar.detail(
                    title: defaultTitle,
                    onBack: _handleStandardBack,
                    actions: topActions,
                  )
                : LumaTopBar.large(
                    title: defaultTitle,
                    onScrollToTop: _scrollToTop,
                    actions: topActions,
                    bottomBuilder: embedPhotoFilterInTopBar
                        ? (_, isInline, topBarContentWidth) =>
                              _LibraryFilterBar(
                                controller: controller,
                                isVideo: false,
                                availableWidth: topBarContentWidth,
                                inline: isInline,
                              )
                        : null,
                  );

            return _SelectionScope(
              active: _selectMode,
              busy: _deleting,
              onCancel: _cancelOrStopSelection,
              child: Scaffold(
                backgroundColor: surfaces.canvas,
                body: LumaPageScope(
                  maxWidth: LumaLayout.contentMaxWidth,
                  child: SafeArea(
                    bottom: !_selectMode,
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            topBar,
                            if (!embedPhotoFilterInTopBar)
                              buildStandaloneFilterBar(),
                            Expanded(child: scrollHost),
                          ],
                        ),
                        if (_selectMode)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: _selectionBar(),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStandardScrollView(
    BuildContext context, {
    required LibraryController controller,
    required MediaController media,
    required List<MediaItem> items,
    required LoadState loadState,
    required bool isVideo,
    required bool showInitialSkeleton,
    required double sideInset,
    required LumaSurfaces surfaces,
  }) {
    final horizontalPadding = EdgeInsets.symmetric(horizontal: sideInset);
    return CustomScrollView(
      key: PageStorageKey(
        'library-scroll-${widget.type.name}-${widget.fixedLibraryKind ?? 'all'}',
      ),
      controller: _scroll,
      // 首入场只构建可视区，动效结束后再预构建约半屏内容。
      cacheExtent: _entrySettled ? LumaLayout.scrollCacheExtent : 0,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (controller.isRefreshing)
          SliverToBoxAdapter(
            child: LinearProgressIndicator(
              minHeight: 2,
              color: surfaces.accent,
              backgroundColor: surfaces.sunken,
            ),
          ),
        if (isVideo && controller.hasExtraFilters)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              sideInset,
              LumaSpacing.xxs,
              sideInset,
              LumaSpacing.xs,
            ),
            sliver: SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerLeft,
                child: ActiveFilterBar(controller: controller),
              ),
            ),
          ),
        if (showInitialSkeleton && isVideo)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              sideInset,
              LumaSpacing.sm,
              sideInset,
              LumaSpacing.xl,
            ),
            sliver: const SliverToBoxAdapter(child: MediaGridSkeleton(items: 8)),
          )
        else if (showInitialSkeleton)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              sideInset,
              LumaSpacing.xs,
              sideInset,
              LumaSpacing.xl,
            ),
            sliver: const SliverToBoxAdapter(child: PhotoMasonrySkeleton()),
          )
        else if (loadState == LoadState.error && items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: ErrorState(onRetry: controller.refresh),
          )
        else if (items.isEmpty && controller.hasExtraFilters)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              title: isVideo ? '没有匹配的视频' : '没有匹配的照片',
              message: '当前筛选条件下没有内容，可清除筛选后重新查看。',
              icon: Icons.filter_alt_off_outlined,
              action: LumaButton(
                label: '清除筛选条件',
                variant: LumaButtonVariant.secondary,
                onPressed: () => controller.clearFilters(includeType: true),
              ),
            ),
          )
        else if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              title: widget.fixedLibraryKind == 'personal'
                  ? '还没有个人视频'
                  : isVideo
                  ? '视频库还没有内容'
                  : '照片库还没有内容',
              message: !isVideo && widget.onUploadImages != null
                  ? '可直接上传本地照片，或前往设置扫描照片媒体源。'
                  : '在设置中添加对应媒体源并完成扫描后，内容会显示在这里。',
              icon: isVideo
                  ? Icons.video_library_outlined
                  : Icons.photo_library_outlined,
              action: !isVideo && widget.onUploadImages != null
                  ? LumaButton(
                      label: '上传图片',
                      icon: Icons.upload_rounded,
                      onPressed: _openUpload,
                    )
                  : null,
            ),
          )
        else ...[
          if (loadState == LoadState.error)
            SliverPadding(
              padding: horizontalPadding,
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: LumaSpacing.sm),
                  child: LumaBanner(
                    tone: LumaBannerTone.error,
                    title: '媒体库刷新失败',
                    message: '当前仍显示相同筛选条件下的上次结果。',
                    actionLabel: '重新刷新',
                    onAction: controller.refresh,
                  ),
                ),
              ),
            ),
          if (isVideo)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                sideInset,
                LumaSpacing.xs,
                sideInset,
                LumaSpacing.xs,
              ),
              sliver: ResponsiveMediaSliverGrid(
                items: items,
                heroTagPrefix: 'videos',
                onTap: widget.onOpenMedia,
                onFavorite: (item) =>
                    context.toggleFavoriteWithFeedback(media, item),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                sideInset,
                LumaSpacing.xs,
                sideInset,
                LumaSpacing.xs,
              ),
              sliver: SliverMasonryGrid(
                gridDelegate: const _LibraryMasonryGridDelegate(),
                mainAxisSpacing: LumaSpacing.xxs,
                crossAxisSpacing: LumaSpacing.xxs,
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = items[index];
                    final heroTag = 'photos-${item.id}';
                    return MasonryMediaTile(
                      key: ValueKey(item.id),
                      item: item,
                      heroTag: heroTag,
                      onTap: () => _onMediaTap(item, heroTag: heroTag),
                      onLongPress: _deleting
                          ? null
                          : () => _onPhotoLongPress(item),
                      onToggleSelect: _deleting
                          ? null
                          : () => _enterOrToggleSelectItem(item),
                      onSecondaryTapDown: _deleting
                          ? null
                          : (_) => unawaited(_showPhotoContextActions(item)),
                      onFavorite: (item.type == MediaType.image)
                          ? () =>
                                context.toggleFavoriteWithFeedback(media, item)
                          : null,
                      selectionMode: _selectMode,
                      selected: _selectedIds.contains(item.id),
                    );
                  },
                  childCount: items.length,
                  addAutomaticKeepAlives: false,
                  addRepaintBoundaries: true,
                ),
              ),
            ),
          if (controller.hasLoadMoreError)
            SliverPadding(
              padding: horizontalPadding,
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: LumaSpacing.xs),
                  child: LumaBanner(
                    tone: LumaBannerTone.error,
                    title: '下一页加载失败',
                    message: '已加载的项目不会丢失，可以继续重试。',
                    actionLabel: '重试下一页',
                    onAction: controller.loadMore,
                  ),
                ),
              ),
            )
          else if (controller.isLoadingMore)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: LumaSpacing.md),
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: surfaces.accent,
                    ),
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: _selectMode ? 120 : LumaLayout.pagePaddingBottom,
            ),
          ),
        ],
      ],
    );
  }

  /// TV 端保留既有的规则网格、焦点集合与十英尺页头，仅同步清晰中文文案。
  Widget _buildTelevisionPage(
    BuildContext context, {
    required LibraryController controller,
    required MediaController media,
    required List<MediaItem> items,
    required LoadState loadState,
    required bool isVideo,
    required String title,
    required bool showInitialSkeleton,
  }) {
    final scrollContent = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: LumaTvLayout.contentMaxWidth,
        ),
        child: CustomScrollView(
          key: PageStorageKey(
            'library-scroll-${widget.type.name}-${widget.fixedLibraryKind ?? 'all'}',
          ),
          controller: _scroll,
          cacheExtent: _entrySettled ? LumaLayout.scrollCacheExtent : 0,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (controller.isRefreshing)
              const SliverToBoxAdapter(
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (showInitialSkeleton)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  LumaLayout.pagePaddingH,
                  LumaSpacing.sm,
                  LumaLayout.pagePaddingH,
                  LumaSpacing.xl,
                ),
                sliver: SliverToBoxAdapter(child: MediaGridSkeleton(items: 8)),
              )
            else if (loadState == LoadState.error && items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: ErrorState(onRetry: controller.refresh),
              )
            else if (items.isEmpty && controller.hasExtraFilters)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  title: isVideo ? '没有匹配的视频' : '没有匹配的照片',
                  message: '当前筛选条件下没有内容，可清除筛选后重新查看。',
                  icon: Icons.filter_alt_off_outlined,
                  action: LumaButton(
                    label: '清除筛选条件',
                    variant: LumaButtonVariant.secondary,
                    onPressed: () => controller.clearFilters(includeType: true),
                  ),
                ),
              )
            else if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  title: widget.fixedLibraryKind == 'personal'
                      ? '还没有个人视频'
                      : isVideo
                      ? '视频库还没有内容'
                      : '照片库还没有内容',
                  message: !isVideo && widget.onUploadImages != null
                      ? '可直接上传本地照片，或前往设置扫描照片媒体源。'
                      : '在设置中添加对应媒体源并完成扫描后，内容会显示在这里。',
                  icon: isVideo
                      ? Icons.video_library_outlined
                      : Icons.photo_library_outlined,
                  action: !isVideo && widget.onUploadImages != null
                      ? LumaButton(
                          label: '上传图片',
                          icon: Icons.upload_rounded,
                          onPressed: _openUpload,
                        )
                      : null,
                ),
              )
            else ...[
              if (loadState == LoadState.error)
                SliverToBoxAdapter(
                  child: ErrorState(
                    compact: true,
                    title: '媒体库刷新失败',
                    message: '当前仍显示相同筛选条件下的上次结果。',
                    retryLabel: '重新刷新',
                    onRetry: controller.refresh,
                  ),
                ),
              if (isVideo)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    LumaLayout.pagePaddingH,
                    LumaSpacing.sm,
                    LumaLayout.pagePaddingH,
                    LumaSpacing.xs,
                  ),
                  sliver: TvMediaSliverGrid(
                    items: items,
                    onTap: widget.onOpenMedia,
                    reveal: _tvRevealSafe,
                  ),
                )
              else
                // TV 照片保持规则网格与统一画框 contain，保证上下方向导航可预测。
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    LumaLayout.pagePaddingH,
                    LumaSpacing.sm,
                    LumaLayout.pagePaddingH,
                    LumaSpacing.xs,
                  ),
                  sliver: TvMediaSliverGrid(
                    items: items,
                    onTap: _onMediaTap,
                    artworkFit: BoxFit.contain,
                    reveal: _tvRevealSafe,
                    selectionMode: _selectMode,
                    selectedIds: _selectedIds,
                    onLongPress: _selectMode ? null : widget.onLongPressMedia,
                  ),
                ),
              if (controller.hasLoadMoreError)
                SliverToBoxAdapter(
                  child: ErrorState(
                    compact: true,
                    title: '下一页加载失败',
                    message: '已加载的项目不会丢失，可以继续重试。',
                    retryLabel: '重试下一页',
                    onRetry: controller.loadMore,
                  ),
                )
              else if (controller.isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      LumaLayout.pagePaddingH,
                      LumaSpacing.xs,
                      LumaLayout.pagePaddingH,
                      LumaSpacing.xl,
                    ),
                    child: Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                )
              else
                const SliverToBoxAdapter(
                  child: SizedBox(height: LumaSpacing.xl),
                ),
            ],
          ],
        ),
      ),
    );

    final scrollHost = PreserveCoveredScroll(
      controller: _scroll,
      child: LayoutBuilder(
        builder: (context, constraints) => TvFocusCollection(
          itemIds: _tvIds,
          axis: Axis.vertical,
          columns: const TvMediaGridGeometry().columnsFor(
            constraints.maxWidth.clamp(0, LumaTvLayout.contentMaxWidth) -
                2 * LumaLayout.pagePaddingH,
          ),
          revealIndex: _tvRevealSafe.revealIndex,
          child: scrollContent,
        ),
      ),
    );

    final tvPage = Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TvLibraryHeader(
            title: title,
            isVideo: isVideo,
            showBack: !widget.inShell && !widget.embedded,
            hasExtraFilters: controller.hasExtraFilters,
            favoritesOnly: controller.favoritesOnly,
            sort: controller.sort,
            onSearch: widget.embedded ? null : widget.onOpenSearch,
            onUpload: isVideo || widget.onUploadImages == null
                ? null
                : _openUpload,
            onRefresh: controller.refresh,
            onFilters: _openFilters,
            onFavorites: (selected) =>
                controller.applyFilters(LibraryFilters(favoritesOnly: selected)),
            onSort: controller.setSort,
            onClear: controller.clearFilters,
            selectionMode: _selectMode,
            selectedCount: _selectedIds.length,
            onToggleSelect: isVideo ? null : _toggleSelectionMode,
            onDeleteSelected: isVideo ? null : _deleteSelected,
            onSelectAll: isVideo ? null : _selectAllLoaded,
            onCancelSelection: isVideo ? null : _cancelOrStopSelection,
            deleting: _deleting,
            deleteTotal: _deleteTotal,
            deleteDone: _deleteDone,
          ),
          Expanded(child: scrollHost),
        ],
      ),
    );
    if (widget.embedded) return tvPage;
    final framedTvPage = widget.inShell
        ? tvPage
        : TvKeyBindings(child: TvContentFrame(child: tvPage));
    return _SelectionScope(
      active: _selectMode,
      busy: _deleting,
      television: true,
      onCancel: _cancelOrStopSelection,
      child: framedTvPage,
    );
  }

  /// 普通端独立页返回处理：优先正常出栈，深链无历史时回退至影视主分支。
  void _handleStandardBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      unawaited(navigator.maybePop());
      return;
    }
    GoRouter.maybeOf(context)?.go(AppDestination.videos.path);
  }

  /// 普通端顶栏右上角动作：照片页最多保留上传与多选 2 枚圆钮；
  /// 个人视频页展示搜索圆钮，极窄屏（< 360dp）补齐「更多操作」菜单以保持筛选排序可达。
  List<Widget> _standardTopBarActions(
    BuildContext context, {
    required LibraryController controller,
    required bool isVideo,
    required double availableWidth,
  }) {
    if (!isVideo) {
      return [
        if (widget.onUploadImages != null)
          LumaIconButton(
            icon: Icons.add_photo_alternate_outlined,
            tooltip: '上传图片',
            variant: LumaIconButtonVariant.surface,
            onPressed: _openUpload,
          ),
        LumaIconButton(
          icon: _selectMode ? Icons.close_rounded : Icons.checklist_rounded,
          tooltip: _selectMode ? '取消选择' : '选择照片',
          variant: LumaIconButtonVariant.surface,
          selected: _selectMode,
          // 删除进行中点击解释为停止剩余批次，避免误以为已取消后台删除。
          onPressed: _selectMode && _deleting
              ? _requestDeleteStop
              : _toggleSelectionMode,
        ),
      ];
    }

    final actions = <Widget>[
      if (!widget.embedded)
        LumaIconButton(
          icon: Icons.search_rounded,
          tooltip: '搜索',
          variant: LumaIconButtonVariant.surface,
          onPressed: widget.onOpenSearch,
        ),
    ];
    if (availableWidth < 360) {
      final currentSort = controller.sort;
      actions.add(
        LumaMenuButton<String>(
          tooltip: '更多操作',
          sheetTitle: '筛选与排序',
          items: [
            LumaMenuItem<String>(
              value: 'filter',
              label: '筛选',
              icon: Icons.tune_rounded,
              selected: controller.hasExtraFilters,
            ),
            for (final sort in MediaSort.values)
              LumaMenuItem<String>(
                value: 'sort:${sort.name}',
                label: LibrarySortButton.labelOf(sort),
                icon: Icons.swap_vert_rounded,
                selected: sort == currentSort,
              ),
          ],
          onSelected: (value) {
            if (value == 'filter') {
              unawaited(_openFilters());
              return;
            }
            if (value.startsWith('sort:')) {
              final name = value.substring(5);
              for (final sort in MediaSort.values) {
                if (sort.name == name) {
                  controller.setSort(sort);
                  break;
                }
              }
            }
          },
          builder: (context, openMenu) => LumaIconButton(
            icon: Icons.more_vert_rounded,
            tooltip: '更多操作',
            variant: LumaIconButtonVariant.surface,
            badgeDot: controller.hasExtraFilters,
            onPressed: openMenu,
          ),
        ),
      );
    }
    return actions;
  }

  /// 进入或退出照片批量选择；删除进行中锁定退出，只能先停止批次。
  void _toggleSelectionMode() {
    if (_deleting || widget.type != MediaType.image) return;
    setState(() {
      _selectMode = !_selectMode;
      _selectedIds.clear();
      _selectionError = null;
    });
  }

  /// 非 TV 照片长按直接进入批量选择并勾选该照片；已在选择态时切换其选中态。
  void _onPhotoLongPress(MediaItem item) {
    if (_deleting || widget.type != MediaType.image) return;
    setState(() {
      if (!_selectMode) {
        _selectMode = true;
        _selectedIds.add(item.id);
      } else if (!_selectedIds.remove(item.id)) {
        _selectedIds.add(item.id);
      }
      _selectionError = null;
    });
  }

  /// 桌面悬停左上角勾选圈：若未进入选择态则先进入并选中当前项，否则切换选中。
  void _enterOrToggleSelectItem(MediaItem item) {
    if (_deleting || widget.type != MediaType.image) return;
    setState(() {
      if (!_selectMode) {
        _selectMode = true;
        _selectedIds.add(item.id);
      } else if (!_selectedIds.remove(item.id)) {
        _selectedIds.add(item.id);
      }
      _selectionError = null;
    });
  }

  /// 桌面右键照片卡片弹出的快捷操作弹层：查看信息、收藏、选择与删除。
  Future<void> _showPhotoContextActions(MediaItem item) async {
    if (_deleting || widget.type != MediaType.image) return;
    final media = AppScope.of(context).media;
    final live = media.findById(item.id) ?? item;
    final picked = await showLumaChoiceSheet<_PhotoContextAction>(
      context,
      title: live.title,
      selectedValue: null,
      choices: [
        const LumaChoiceOption(
          value: _PhotoContextAction.info,
          label: '查看信息',
          icon: Icons.info_outline_rounded,
        ),
        LumaChoiceOption(
          value: _PhotoContextAction.favorite,
          label: live.isFavorite ? '取消收藏' : '收藏',
          icon: live.isFavorite
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
        ),
        const LumaChoiceOption(
          value: _PhotoContextAction.select,
          label: '选择',
          icon: Icons.checklist_rounded,
        ),
        const LumaChoiceOption(
          value: _PhotoContextAction.delete,
          label: '删除',
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (!mounted || picked == null) return;
    switch (picked) {
      case _PhotoContextAction.info:
        await showImageInfoSheet(
          context,
          item: live,
          onTagTap: (tagId, tagName) {
            if (!mounted) return;
            final scope = AppScope.of(context);
            scope.searchRequest.value = SearchRequest(
              label: tagName,
              tagId: tagId.isEmpty ? null : tagId,
            );
            GoRouter.maybeOf(context)?.goNamed(AppDestination.search.routeName);
          },
        );
      case _PhotoContextAction.favorite:
        await context.toggleFavoriteWithFeedback(media, live);
      case _PhotoContextAction.select:
        _enterOrToggleSelectItem(live);
      case _PhotoContextAction.delete:
        await _deleteSinglePhoto(live);
    }
  }

  Future<void> _deleteSinglePhoto(MediaItem item) async {
    final media = AppScope.of(context).media;
    if (_deleting || _confirmingDelete) return;
    final generation = media.sessionGeneration;
    _confirmingDelete = true;
    bool confirmed;
    try {
      confirmed = await confirmImageDeletion(context, count: 1);
    } finally {
      _confirmingDelete = false;
    }
    if (!mounted || !confirmed || generation != media.sessionGeneration) return;
    try {
      await media.deleteImage(item.id);
      if (mounted) {
        setState(() => _selectedIds.remove(item.id));
      }
    } on Object catch (error) {
      if (!mounted) return;
      context.showLumaSnack('删除失败：${presentUserError(error)}');
    }
  }

  /// 普通态退出选择；删除中改为请求停止剩余批次（当前请求完成即止）。
  void _cancelOrStopSelection() {
    if (!_selectMode) return;
    if (_deleting) {
      _requestDeleteStop();
      return;
    }
    _toggleSelectionMode();
  }

  /// 请求批次在下一个 await 边界停止；不中断已发出的删除请求。
  void _requestDeleteStop() {
    if (!_deleting || _deleteStop) return;
    setState(() => _deleteStop = true);
  }

  /// 切换单个已加载项的选中态；不在选择态或删除中时忽略。
  void _toggleSelectItem(MediaItem item) {
    if (!_selectMode || _deleting || widget.type != MediaType.image) return;
    setState(() {
      if (!_selectedIds.remove(item.id)) _selectedIds.add(item.id);
      _selectionError = null;
    });
  }

  /// 仅全选当前已加载的项目，避免暗示覆盖远端未加载分页。
  void _selectAllLoaded() {
    final controller = _controller;
    if (!_selectMode || _deleting || controller == null) return;
    setState(() {
      _selectedIds.addAll(controller.visibleItems().map((item) => item.id));
      _selectionError = null;
    });
  }

  /// 删除前确认并逐条请求后端；每项完成后更新进度与选择集合。
  /// 会话切换（换服/重连）立即停止并清空选择，避免把旧勾选误删到新服务器。
  Future<void> _deleteSelected() async {
    final media = AppScope.of(context).media;
    // 确认等待期也要防重入：重复点击删除不会再起第二个确认框。
    if (_deleting || _confirmingDelete || _selectedIds.isEmpty) return;
    final generation = media.sessionGeneration;
    _confirmingDelete = true;
    bool confirmed;
    try {
      confirmed = await confirmImageDeletion(
        context,
        count: _selectedIds.length,
      );
    } finally {
      _confirmingDelete = false;
    }
    if (!mounted ||
        !confirmed ||
        _deleting ||
        generation != media.sessionGeneration) {
      return;
    }
    final ids = _selectedIds.toList(growable: false);
    setState(() {
      _deleting = true;
      _deleteStop = false;
      _deleteTotal = ids.length;
      _deleteDone = 0;
      _selectionError = null;
    });
    var failures = 0;
    var stopped = false;
    var sessionChanged = false;
    for (final id in ids) {
      if (!mounted || _deleteStop || generation != media.sessionGeneration) {
        stopped = _deleteStop && generation == media.sessionGeneration;
        sessionChanged = generation != media.sessionGeneration;
        break;
      }
      try {
        await media.deleteImage(id);
        if (!mounted) return;
        setState(() {
          _selectedIds.remove(id);
          _deleteDone++;
        });
      } on Object {
        if (!mounted) return;
        setState(() {
          failures++;
          _deleteDone++;
        });
      }
    }
    if (!mounted) return;
    setState(() {
      _deleting = false;
      _deleteStop = false;
      _deleteTotal = 0;
      _deleteDone = 0;
      if (sessionChanged) {
        // 新会话下旧勾选可能指向不同媒体，必须整体作废；
        // 保留选择态仅作提示承载，由用户显式退出。
        _selectedIds.clear();
        _selectionError = '连接已更改，已清空选择';
      } else {
        _selectionError = failures == 0
            ? (stopped ? '已停止剩余删除' : null)
            : '有 $failures 项删除失败，仍在选择列表中，可重试';
        if (_selectedIds.isEmpty && !stopped) _selectMode = false;
      }
    });
  }

  /// 选择态下点击卡片只切换选中；否则进入预览。
  void _onMediaTap(MediaItem item, {String? heroTag}) {
    if (_selectMode) {
      _toggleSelectItem(item);
      return;
    }
    _openGallery(item, heroTag: heroTag);
  }

  /// 悬浮选择操作栏：呈现与回调在 [LibrarySelectionBar]，状态由页面持有。
  Widget _selectionBar() => LibrarySelectionBar(
    selectedCount: _selectedIds.length,
    deleting: _deleting,
    deleteTotal: _deleteTotal,
    deleteDone: _deleteDone,
    onSelectAll: _selectAllLoaded,
    onDelete: _deleteSelected,
    onCancelOrStop: _cancelOrStopSelection,
    error: _selectionError,
  );

  /// 上传页关闭后只刷新当前查询，已加载照片在刷新失败时仍然保留。
  Future<void> _openUpload() async {
    final upload = widget.onUploadImages;
    if (upload == null || _uploadPageOpen) return;
    _uploadPageOpen = true;
    try {
      final uploaded = await upload();
      if (mounted && uploaded) await _controller?.refresh();
    } finally {
      _uploadPageOpen = false;
    }
  }

  Future<void> _openFilters() async {
    final controller = _controller;
    if (controller == null) return;
    final result = await showLibraryFilterSheet(
      context,
      controller.filters,
      showWatchStatus: widget.type == MediaType.video,
    );
    if (result != null) controller.applyFilters(result);
  }

  Future<void> _waitForEntrySettle() async {
    await Future.wait<void>([
      waitForRouteTransition(context),
      waitForShellEntrySettle(context),
    ]);
  }

  /// 导航动效结束后恢复屏外缓存，避免首入场同时解码不可见缩略图。
  Future<void> _restoreScrollCacheAfter(Future<void> gate) async {
    await gate;
    if (!mounted || _entrySettled) return;
    setState(() => _entrySettled = true);
  }
}

/// 媒体库筛选栏：照片页展示「全部 | 收藏」凹槽分段与排序胶囊，在大标题顶栏内按宽窄自动切单行或折行；
/// 个人视频页在宽屏展示观看状态分段 + 收藏 + 排序，在窄屏（< 400dp）切换为贴齐页边距的横向胶囊滚条。
class _LibraryFilterBar extends StatelessWidget {
  const _LibraryFilterBar({
    required this.controller,
    required this.isVideo,
    required this.availableWidth,
    this.padding = EdgeInsets.zero,
    this.inline = false,
  });

  final LibraryController controller;
  final bool isVideo;

  /// 扣除左右页边距后的局部内容宽度，用于判定个人视频筛选条是否切为横向胶囊滚条。
  final double availableWidth;

  /// 独立筛选栏外边距；窄屏个人视频直接施加在横滚容器内，保证首枚胶囊贴齐页边距且滚动不被硬裁切。
  final EdgeInsets padding;

  /// 宽屏大标题内联形态：照片分段靠左、排序胶囊贴近右侧动作组，与标题同一行垂直居中。
  final bool inline;

  @override
  Widget build(BuildContext context) {
    if (!isVideo) {
      final segmented = LumaSegmented<bool>(
        options: const [
          LumaSegmentOption(value: false, label: '全部'),
          LumaSegmentOption(value: true, label: '收藏'),
        ],
        value: controller.favoritesOnly,
        onChanged: (favoritesOnly) => controller.applyFilters(
          LibraryFilters(favoritesOnly: favoritesOnly),
        ),
      );
      final sortButton = LibrarySortButton(
        value: controller.sort,
        onChanged: controller.setSort,
        showDuration: false,
        compact: true,
      );

      final Widget content = inline
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: segmented,
                  ),
                ),
                const SizedBox(width: LumaSpacing.sm),
                sortButton,
              ],
            )
          : SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: LumaSpacing.xs,
                runSpacing: LumaSpacing.xxs,
                children: [segmented, sortButton],
              ),
            );
      if (padding == EdgeInsets.zero) return content;
      return Padding(padding: padding, child: content);
    }

    final favoritePill = LumaPill(
      label: '收藏',
      icon: controller.favoritesOnly
          ? Icons.favorite_rounded
          : Icons.favorite_border_rounded,
      selected: controller.favoritesOnly,
      accentSelected: true,
      elevated: true,
      onTap: () => controller.applyFilters(
        LibraryFilters(
          status: controller.status,
          favoritesOnly: !controller.favoritesOnly,
        ),
      ),
    );
    final sortButton = LibrarySortButton(
      value: controller.sort,
      onChanged: controller.setSort,
      showDuration: true,
      compact: true,
    );

    if (availableWidth < 400) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: Row(
          children: [
            for (final option in _watchStatusOptions) ...[
              LumaPill(
                label: option.label,
                selected: controller.status == option.value,
                elevated: true,
                onTap: () => controller.applyFilters(
                  LibraryFilters(
                    status: option.value,
                    favoritesOnly: controller.favoritesOnly,
                  ),
                ),
              ),
              const SizedBox(width: LumaSpacing.xs),
            ],
            favoritePill,
            const SizedBox(width: LumaSpacing.xs),
            sortButton,
          ],
        ),
      );
    }

    final content = SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: LumaSpacing.sm,
        runSpacing: LumaSpacing.xxs,
        children: [
          LumaSegmented<WatchStatus?>(
            options: _watchStatusOptions,
            value: controller.status,
            onChanged: (status) => controller.applyFilters(
              LibraryFilters(
                status: status,
                favoritesOnly: controller.favoritesOnly,
              ),
            ),
          ),
          Wrap(
            spacing: LumaSpacing.xs,
            runSpacing: LumaSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [favoritePill, sortButton],
          ),
        ],
      ),
    );
    if (padding == EdgeInsets.zero) return content;
    return Padding(padding: padding, child: content);
  }
}

const _watchStatusOptions = <LumaSegmentOption<WatchStatus?>>[
  LumaSegmentOption(value: null, label: '全部'),
  LumaSegmentOption(value: WatchStatus.unwatched, label: '未看'),
  LumaSegmentOption(value: WatchStatus.watching, label: '观看中'),
  LumaSegmentOption(value: WatchStatus.watched, label: '已看'),
];

/// 与共享瀑布流共用响应式列数断点，直接在布局阶段选列数以避免滚动期频繁重建。
class _LibraryMasonryGridDelegate extends SliverSimpleGridDelegate {
  const _LibraryMasonryGridDelegate();

  @override
  int getCrossAxisCount(
    SliverConstraints constraints,
    double crossAxisSpacing,
  ) => LumaLayout.gridColumns(constraints.crossAxisExtent);

  @override
  bool shouldRelayout(_LibraryMasonryGridDelegate oldDelegate) => false;
}

/// 选择态下的返回/Escape 作用域：路由 PopScope 拦截系统返回并先退出选择，
/// FocusScope 在键盘上把 Back/Escape 映射为同一取消动作，避免双重处理。
/// 删除进行中 [busy] 为 true：返回只请求停止剩余批次，既不清空勾选也不出栈。
class _SelectionScope extends StatelessWidget {
  const _SelectionScope({
    required this.active,
    required this.busy,
    required this.onCancel,
    required this.child,
    this.television = false,
  });

  /// 是否处于选择态；false 时按键与返回都透传给下层。
  final bool active;

  /// 是否正在执行批量删除；true 时 Back/Escape 只请求停止剩余批次。
  final bool busy;

  /// 是否运行在 TV 端；非 TV 端系统返回仅走 [PopScope]，避免与 goBack 键重复触发。
  final bool television;

  /// 非删除态的退出选择，或删除态的停止剩余批次；由调用方按 [busy] 判定。
  final VoidCallback onCancel;

  final Widget child;

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (!active) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final isBack =
        key == LogicalKeyboardKey.escape ||
        (television && key == LogicalKeyboardKey.goBack);
    if (!isBack) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) onCancel();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !active,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && active) onCancel();
    },
    child: FocusScope(onKeyEvent: _handleKey, child: child),
  );
}
