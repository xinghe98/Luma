// 影视页：普通端提供统一限宽页头与分段视图（全部/电影/电视剧/个人视频），
// 在页内平滑切换货架总览与分类网格；TV 端保持既有页头、海报货架与六格个人视频预览。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../app/controllers/media_controller.dart';
import '../../core/extensions.dart';
import '../../core/theme.dart';
import '../../data/models/api_catalog.dart';
import '../../data/models/media_item.dart';
import '../../data/models/media_types.dart';
import '../../shared/interaction/luma_focusable_surface.dart';
import '../../shared/layout/preserve_covered_scroll.dart';
import '../../shared/media/media_actions.dart';
import '../../shared/media/media_card.dart';
import '../../shared/media/responsive_media_grid.dart';
import '../../shared/states/empty_state.dart';
import '../../shared/states/error_state.dart';
import '../../shared/states/skeleton.dart';
import '../../shared/ui/luma_ui.dart';
import '../library/library_controller.dart';
import '../shell/shell_entry_gate.dart';
import 'catalog_controller.dart';
import 'catalog_store.dart';
import 'widgets/catalog_card.dart';
import 'widgets/tv_catalog_header.dart';
import 'widgets/tv_catalog_shelf.dart';

export 'catalog_collection_page.dart';

part 'widgets/catalog_shelf.dart';

/// 普通端影视页的四个互斥分段：总览货架、电影、电视剧与个人视频。
enum _CatalogSegment {
  all('全部'),
  movies('电影'),
  series('电视剧'),
  personal('个人视频');

  const _CatalogSegment(this.label);

  final String label;
}

/// 电影与电视剧网格的本地排序维度。
enum _CatalogSort {
  recent('最近更新'),
  rating('评分最高'),
  year('年份最新');

  const _CatalogSort(this.label);

  final String label;
}

/// 影视总览与页内分类浏览页，兼容原有路由回调以保留深链与 TV 分类入口。
class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    required this.onOpenCatalog,
    required this.onOpenPersonalMedia,
    required this.onOpenSearch,
    required this.onOpenMovies,
    required this.onOpenSeries,
    required this.onOpenPersonalVideos,
  });

  final CatalogOpenCallback onOpenCatalog;
  final MediaOpenCallback onOpenPersonalMedia;
  final VoidCallback onOpenSearch;
  final ValueChanged<List<CatalogItem>> onOpenMovies;
  final ValueChanged<List<CatalogItem>> onOpenSeries;

  /// 打开完整个人视频列表，并携带当前分区已经加载的条目作为首帧数据。
  final ValueChanged<List<MediaItem>> onOpenPersonalVideos;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage>
    with AutomaticKeepAliveClientMixin<CatalogPage> {
  CatalogController? _movies;
  CatalogController? _series;
  LibraryController? _personalVideos;
  LibraryController? _personalFull;
  CatalogStore? _catalogStore;

  /// 各分段各自持有滚动控制器，结合 PageStorageKey 保留独立滚动位置。
  final Map<_CatalogSegment, ScrollController> _scrollControllers = {
    for (final segment in _CatalogSegment.values) segment: ScrollController(),
  };
  final _seriesSectionKey = GlobalKey();
  final _personalSectionKey = GlobalKey();

  _CatalogSegment _segment = _CatalogSegment.all;
  final Map<CatalogKind, _CatalogSort> _catalogSort = {
    CatalogKind.movie: _CatalogSort.recent,
    CatalogKind.series: _CatalogSort.recent,
  };
  final Map<CatalogKind, bool> _catalogFavoritesOnly = {
    CatalogKind.movie: false,
    CatalogKind.series: false,
  };

  Future<void>? _entryGate;
  bool _entrySettled = false;
  bool _loadCheckScheduled = false;
  bool _personalMoreCheckScheduled = false;
  bool _entryFocused = false;
  bool _isScrolled = false;

  /// TV 个人视频预览固定展示的条数。
  static const _tvPersonalPreviewCount = 6;

  /// 普通端个人视频分段与总览分页配置。
  static const _personalFullPageSize = 18;

  ScrollController get _tvScroll => _scrollControllers[_CatalogSegment.all]!;
  ScrollController _scrollFor(_CatalogSegment segment) =>
      _scrollControllers[segment]!;
  ScrollController get _activeScroll => _scrollFor(_segment);

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_movies != null) return;
    final dependencies = AppScope.of(context);
    final prewarmer = dependencies.mediaBranchPrewarmer;
    _catalogStore = dependencies.catalog;
    _movies = CatalogController(
      dependencies.catalog,
      kind: CatalogKind.movie,
      initialItems: prewarmer.catalogItems(CatalogKind.movie),
    );
    _series = CatalogController(
      dependencies.catalog,
      kind: CatalogKind.series,
      initialItems: prewarmer.catalogItems(CatalogKind.series),
    );
    _personalVideos = LibraryController(
      fixedType: MediaType.video,
      fixedLibraryKind: 'personal',
      media: dependencies.media,
      pageSize: 6,
    );
    // 先提交稳定首帧；入场动效结束后再刷新电影与邻近分区。
    final entryGate = waitForShellEntrySettle(context);
    _entryGate = entryGate;
    _movies!.ensureLoadedAfter(entryGate);
    _restoreScrollCacheAfter(entryGate);
    _scheduleUpcomingLoadCheck();
  }

  @override
  void dispose() {
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    _movies?.dispose();
    _series?.dispose();
    _personalVideos?.dispose();
    _personalFull?.dispose();
    super.dispose();
  }

  Future<void> _refresh() {
    final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
    if (!isTelevision) {
      switch (_segment) {
        case _CatalogSegment.all:
          break;
        case _CatalogSegment.movies:
          return _movies!.load();
        case _CatalogSegment.series:
          return _series!.load();
        case _CatalogSegment.personal:
          return _ensurePersonalFull().refresh();
      }
    }
    final requests = <Future<void>>[
      if (_movies!.hasStarted) _movies!.load(),
      if (_series!.hasStarted) _series!.load(),
      if (_personalVideos!.hasStarted) _personalVideos!.refresh(),
    ];
    return requests.isEmpty ? Future.value() : Future.wait(requests);
  }

  LibraryController _ensurePersonalFull() {
    final existing = _personalFull;
    if (existing != null) return existing;
    final dependencies = AppScope.of(context);
    final created = LibraryController(
      fixedType: MediaType.video,
      fixedLibraryKind: 'personal',
      media: dependencies.media,
      initialItems: _personalVideos!.visibleItems(),
      pageSize: _personalFullPageSize,
    );
    _personalFull = created;
    return created;
  }

  /// 切换普通端分段并按需触发目标分区加载，同时同步顶栏滚动状态。
  void _selectSegment(_CatalogSegment next) {
    if (_segment == next) return;
    setState(() {
      _segment = next;
      _isScrolled = false;
    });
    switch (next) {
      case _CatalogSegment.all:
        _scheduleUpcomingLoadCheck();
      case _CatalogSegment.movies:
        if (!_movies!.hasStarted) unawaited(_movies!.ensureLoaded());
      case _CatalogSegment.series:
        if (!_series!.hasStarted) unawaited(_series!.ensureLoaded());
      case _CatalogSegment.personal:
        final personalFull = _ensurePersonalFull();
        if (!personalFull.hasStarted) {
          unawaited(personalFull.ensureLoaded());
        }
        _schedulePersonalFillCheck();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncScrolledFlag(_activeScroll);
    });
  }

  void _scheduleUpcomingLoadCheck() {
    if (_loadCheckScheduled) return;
    _loadCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCheckScheduled = false;
      if (!mounted) return;
      final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
      if (!isTelevision && _segment != _CatalogSegment.all) return;
      final series = _series!;
      final personal = _personalVideos!;
      final entryGate = _entryGate ?? Future<void>.value();
      if (!series.hasStarted && _isNearViewport(_seriesSectionKey)) {
        series.ensureLoadedAfter(entryGate);
        return;
      }
      if (!personal.hasStarted && _isNearViewport(_personalSectionKey)) {
        personal.ensureLoadedAfter(entryGate);
      }
    });
  }

  void _schedulePersonalFillCheck() {
    if (_personalMoreCheckScheduled) return;
    _personalMoreCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _personalMoreCheckScheduled = false;
      if (!mounted || _segment != _CatalogSegment.personal) return;
      final personalFull = _personalFull;
      final scroll = _scrollFor(_CatalogSegment.personal);
      if (personalFull == null || !scroll.hasClients) return;
      final position = scroll.position;
      if (position.extentAfter < 360 &&
          personalFull.hasMore &&
          !personalFull.isLoadingMore &&
          !personalFull.hasLoadMoreError &&
          personalFull.loadState != LoadState.loading) {
        unawaited(personalFull.loadMore());
      }
    });
  }

  bool _isNearViewport(GlobalKey sectionKey) {
    final renderObject = sectionKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return false;
    // 分区顶部进入当前视口下方约四分之一屏时请求，
    // 既避免首屏三路竞争，也不让用户停在空骨架前等待。
    final top = renderObject.localToGlobal(Offset.zero).dy;
    final threshold = MediaQuery.sizeOf(context).height * 1.25;
    return top <= threshold;
  }

  void _scrollToTop() {
    final controller = _activeScroll;
    if (!controller.hasClients) return;
    final position = controller.position;
    if (position.pixels <= position.minScrollExtent) return;
    position.jumpTo(position.minScrollExtent);
  }

  void _syncScrolledFlag(ScrollController controller) {
    if (!controller.hasClients) return;
    final scrolled = controller.position.pixels > 4;
    if (scrolled != _isScrolled && mounted) {
      setState(() => _isScrolled = scrolled);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final movies = _movies!;
    final series = _series!;
    final personalVideos = _personalVideos!;
    final listenables = <Listenable>[
      movies,
      series,
      personalVideos,
      ?_personalFull,
      ?_catalogStore,
    ];
    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
        if (isTelevision) {
          return _buildTelevisionPage(context);
        }
        return _buildStandardPage(context);
      },
    );
  }

  Widget _buildTelevisionPage(BuildContext context) {
    final movies = _movies!;
    final series = _series!;
    final personalVideos = _personalVideos!;
    final personalItems = personalVideos.visibleItems();
    final tvPersonalPreview = personalItems
        .take(_tvPersonalPreviewCount)
        .toList(growable: false);
    final allLoaded =
        movies.hasStarted &&
        series.hasStarted &&
        personalVideos.hasStarted &&
        movies.state == CatalogLoadState.ready &&
        series.state == CatalogLoadState.ready &&
        personalVideos.loadState == LoadState.ready;
    final allEmpty =
        allLoaded &&
        movies.items.isEmpty &&
        series.items.isEmpty &&
        personalItems.isEmpty;
    void openPersonalVideos() => widget.onOpenPersonalVideos(
      personalItems.take(6).toList(growable: false),
    );
    final entry = _entryTarget(
      wantsEntry: TvShellEntry.focusContentOf(context),
      personalItems: personalItems,
    );
    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollUpdateNotification &&
              notification.scrollDelta != 0) {
            _scheduleUpcomingLoadCheck();
          }
          return false;
        },
        // TV 个人视频网格自持集合，不与货架集合嵌套，避免边界方向键被外层截走。
        child: CustomScrollView(
          key: const PageStorageKey('catalog-overview-scroll'),
          controller: _tvScroll,
          physics: const AlwaysScrollableScrollPhysics(),
          cacheExtent: _entrySettled ? LumaLayout.scrollCacheExtent : 0,
          slivers: [
            SliverToBoxAdapter(
              child: TvCatalogHeader(
                onSearch: widget.onOpenSearch,
                onRefresh: _refresh,
                onMovies: () => widget.onOpenMovies(
                  movies.items.take(12).toList(growable: false),
                ),
                onSeries: () => widget.onOpenSeries(
                  series.items.take(12).toList(growable: false),
                ),
                onPersonalVideos: openPersonalVideos,
                autofocusFirst: entry.header,
                onEntryFocused: _completeEntryFocus,
              ),
            ),
            if (allEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.video_library_outlined,
                  title: '影视还没有内容',
                  message: '在设置中添加电影、电视剧或个人视频目录后重新扫描。',
                ),
              )
            else ...[
              SliverToBoxAdapter(
                child: TvCatalogShelfSection(
                  title: '电影',
                  controller: movies,
                  onOpenCatalog: widget.onOpenCatalog,
                  onOpenAll: widget.onOpenMovies,
                  entryFocusId: entry.movieId,
                  onEntryFocused: _completeEntryFocus,
                ),
              ),
              SliverToBoxAdapter(
                child: KeyedSubtree(
                  key: _seriesSectionKey,
                  child: TvCatalogShelfSection(
                    title: '电视剧',
                    controller: series,
                    onOpenCatalog: widget.onOpenCatalog,
                    onOpenAll: widget.onOpenSeries,
                    entryFocusId: entry.seriesId,
                    onEntryFocused: _completeEntryFocus,
                  ),
                ),
              ),
              if (personalItems.isEmpty &&
                  (!personalVideos.hasStarted ||
                      personalVideos.loadState == LoadState.loading))
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: _personalSectionKey,
                    child: TvCatalogShelfPlaceholder(
                      title: '个人视频',
                      onOpenAll: openPersonalVideos,
                    ),
                  ),
                )
              else if (personalItems.isEmpty &&
                  personalVideos.loadState == LoadState.error)
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: _personalSectionKey,
                    child: TvCatalogSectionIssue(
                      title: '个人视频',
                      onRetry: personalVideos.refresh,
                      onOpenAll: openPersonalVideos,
                    ),
                  ),
                )
              else if (personalItems.isEmpty)
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: _personalSectionKey,
                    child: TvCatalogSectionEmpty(
                      title: '个人视频',
                      onOpenAll: openPersonalVideos,
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: _personalSectionKey,
                    child: Padding(
                      padding: const EdgeInsets.only(top: LumaSpacing.lg),
                      child: TvCatalogSectionHeading(
                        title: '个人视频',
                        onOpenAll: openPersonalVideos,
                      ),
                    ),
                  ),
                ),
                if (personalVideos.loadState == LoadState.loading)
                  const SliverToBoxAdapter(
                    child: LinearProgressIndicator(minHeight: 2),
                  )
                else if (personalVideos.loadState == LoadState.error)
                  SliverToBoxAdapter(
                    child: TvCatalogRefreshErrorRetry(
                      onRetry: personalVideos.refresh,
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    LumaLayout.pagePaddingH,
                    LumaSpacing.md,
                    LumaLayout.pagePaddingH,
                    LumaSpacing.xl,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: TvPersonalPreviewGrid(
                      items: tvPersonalPreview,
                      onOpenPersonalMedia: widget.onOpenPersonalMedia,
                      scrollController: _tvScroll,
                      entryFocusId: entry.personalId,
                      onEntryFocused: _completeEntryFocus,
                    ),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.xl)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStandardPage(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final activeScroll = _activeScroll;

    return PopScope(
      canPop: _segment == _CatalogSegment.all,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _segment != _CatalogSegment.all) {
          _selectSegment(_CatalogSegment.all);
        }
      },
      child: Scaffold(
        backgroundColor: surfaces.canvas,
        body: SafeArea(
          bottom: false,
          child: LumaPageScope(
            maxWidth: LumaLayout.contentMaxWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: LumaMotion.forContext(context, LumaMotion.fast),
                  curve: LumaMotion.standard,
                  decoration: BoxDecoration(
                    color: surfaces.canvas,
                    boxShadow: _isScrolled ? elevation.card : const [],
                  ),
                  child: LumaTopBar.large(
                    title: '影视',
                    onScrollToTop: _scrollToTop,
                    actions: [
                      LumaIconButton(
                        icon: Icons.search_rounded,
                        tooltip: '搜索',
                        variant: LumaIconButtonVariant.surface,
                        onPressed: widget.onOpenSearch,
                      ),
                    ],
                    bottomBuilder: (context, isInline, contentWidth) {
                      final bool expandSegmented;
                      if (isInline) {
                        expandSegmented = false;
                      } else {
                        final scaledLabel = MediaQuery.textScalerOf(
                          context,
                        ).scale(12);
                        final minExpandedWidth = 4 * (scaledLabel * 4 + 20) + 8;
                        expandSegmented = contentWidth >= minExpandedWidth;
                      }
                      final segmented = LumaSegmented<_CatalogSegment>(
                        key: const ValueKey('catalog-segment-control'),
                        value: _segment,
                        expanded: expandSegmented,
                        onChanged: _selectSegment,
                        options: const [
                          LumaSegmentOption(
                            value: _CatalogSegment.all,
                            label: '全部',
                          ),
                          LumaSegmentOption(
                            value: _CatalogSegment.movies,
                            label: '电影',
                          ),
                          LumaSegmentOption(
                            value: _CatalogSegment.series,
                            label: '电视剧',
                          ),
                          LumaSegmentOption(
                            value: _CatalogSegment.personal,
                            label: '个人视频',
                          ),
                        ],
                      );
                      // 窄屏撑满以严格对齐标题与搜索钮外缘；宽屏内联及大字号回退为左对齐紧凑横滑。
                      return expandSegmented
                          ? segmented
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: segmented,
                            );
                    },
                  ),
                ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification.metrics.axis == Axis.vertical) {
                        final scrolled = notification.metrics.pixels > 4;
                        if (scrolled != _isScrolled) {
                          setState(() => _isScrolled = scrolled);
                        }
                        if (notification is ScrollUpdateNotification &&
                            notification.scrollDelta != 0) {
                          if (_segment == _CatalogSegment.all) {
                            _scheduleUpcomingLoadCheck();
                          } else if (_segment == _CatalogSegment.personal) {
                            _schedulePersonalFillCheck();
                          }
                        } else if (notification is ScrollMetricsNotification &&
                            _segment == _CatalogSegment.personal) {
                          _schedulePersonalFillCheck();
                        }
                      }
                      return false;
                    },
                    child: PreserveCoveredScroll(
                      controller: activeScroll,
                      child: RefreshIndicator(
                        color: surfaces.accent,
                        backgroundColor: surfaces.raised,
                        onRefresh: _refresh,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final sideInset = LumaPageMetrics.sideInset(
                              constraints.maxWidth,
                              maxWidth: LumaLayout.contentMaxWidth,
                            );
                            return switch (_segment) {
                              _CatalogSegment.all => _buildOverviewScroll(
                                context,
                                sideInset: sideInset,
                              ),
                              _CatalogSegment.movies =>
                                _buildCatalogGridScroll(
                                  context,
                                  kind: CatalogKind.movie,
                                  controller: _movies!,
                                  sideInset: sideInset,
                                ),
                              _CatalogSegment.series =>
                                _buildCatalogGridScroll(
                                  context,
                                  kind: CatalogKind.series,
                                  controller: _series!,
                                  sideInset: sideInset,
                                ),
                              _CatalogSegment.personal =>
                                _buildPersonalGridScroll(
                                  context,
                                  sideInset: sideInset,
                                ),
                            };
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewScroll(
    BuildContext context, {
    required double sideInset,
  }) {
    final movies = _movies!;
    final series = _series!;
    final personalVideos = _personalVideos!;
    final personalItems = personalVideos.visibleItems();
    final allLoaded =
        movies.hasStarted &&
        series.hasStarted &&
        personalVideos.hasStarted &&
        movies.state == CatalogLoadState.ready &&
        series.state == CatalogLoadState.ready &&
        personalVideos.loadState == LoadState.ready;
    final allEmpty =
        allLoaded &&
        movies.items.isEmpty &&
        series.items.isEmpty &&
        personalItems.isEmpty;

    return CustomScrollView(
      key: const PageStorageKey('catalog-overview-scroll'),
      controller: _scrollFor(_CatalogSegment.all),
      physics: const AlwaysScrollableScrollPhysics(),
      cacheExtent: _entrySettled ? LumaLayout.scrollCacheExtent : 0,
      slivers: [
        if (allEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: sideInset),
              child: const EmptyState(
                icon: Icons.video_library_outlined,
                title: '影视还没有内容',
                message: '在设置中添加电影、电视剧或个人视频目录后重新扫描。',
              ),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: _CatalogShelfSection(
              key: const ValueKey('catalog-shelf-movies'),
              title: '电影',
              controller: movies,
              sideInset: sideInset,
              onOpenCatalog: widget.onOpenCatalog,
              onOpenAll: () => _selectSegment(_CatalogSegment.movies),
            ),
          ),
          SliverToBoxAdapter(
            child: KeyedSubtree(
              key: _seriesSectionKey,
              child: _CatalogShelfSection(
                key: const ValueKey('catalog-shelf-series'),
                title: '电视剧',
                controller: series,
                sideInset: sideInset,
                onOpenCatalog: widget.onOpenCatalog,
                onOpenAll: () => _selectSegment(_CatalogSegment.series),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: KeyedSubtree(
              key: _personalSectionKey,
              child: _PersonalVideoShelfSection(
                key: const ValueKey('catalog-shelf-personal'),
                controller: personalVideos,
                items: personalItems,
                sideInset: sideInset,
                onOpenPersonalMedia: widget.onOpenPersonalMedia,
                onFavorite: (item) => context.toggleFavoriteWithFeedback(
                  AppScope.of(context).media,
                  item,
                ),
                onOpenAll: () => _selectSegment(_CatalogSegment.personal),
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: SizedBox(height: LumaLayout.pagePaddingBottom),
          ),
        ],
      ],
    );
  }

  Widget _buildCatalogGridScroll(
    BuildContext context, {
    required CatalogKind kind,
    required CatalogController controller,
    required double sideInset,
  }) {
    final segment = kind == CatalogKind.movie
        ? _CatalogSegment.movies
        : _CatalogSegment.series;
    final sort = _catalogSort[kind]!;
    final favoritesOnly = _catalogFavoritesOnly[kind]!;
    final filtered = _filterAndSortCatalog(
      controller.items,
      sort: sort,
      favoritesOnly: favoritesOnly,
    );

    return CustomScrollView(
      key: PageStorageKey('catalog-segment-${segment.name}'),
      controller: _scrollFor(segment),
      physics: const AlwaysScrollableScrollPhysics(),
      cacheExtent: LumaLayout.scrollCacheExtent,
      slivers: [
        if (controller.items.isNotEmpty)
          SliverToBoxAdapter(
            child: _CatalogSegmentFilterBar(
              sideInset: sideInset,
              sort: sort,
              favoritesOnly: favoritesOnly,
              onSortChanged: (next) =>
                  setState(() => _catalogSort[kind] = next),
              onToggleFavorites: () => setState(
                () => _catalogFavoritesOnly[kind] = !favoritesOnly,
              ),
            ),
          ),
        if (controller.items.isEmpty &&
            (!controller.hasStarted ||
                controller.state == CatalogLoadState.loading))
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              sideInset,
              LumaSpacing.md,
              sideInset,
              LumaLayout.pagePaddingBottom,
            ),
            sliver: const SliverToBoxAdapter(
              child: PosterGridSkeleton(items: 10),
            ),
          )
        else if (controller.items.isEmpty &&
            controller.state == CatalogLoadState.error)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: sideInset),
              child: ErrorState(onRetry: controller.load),
            ),
          )
        else if (controller.items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: sideInset),
              child: EmptyState(
                icon: kind == CatalogKind.movie
                    ? Icons.movie_creation_outlined
                    : Icons.video_collection_outlined,
                title: kind == CatalogKind.movie
                    ? '还没有识别到电影'
                    : '还没有识别到电视剧',
                message: '在设置中把媒体源标记为对应类型，然后重新扫描。',
              ),
            ),
          )
        else ...[
          if (controller.state == CatalogLoadState.loading)
            const SliverToBoxAdapter(
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (controller.state == CatalogLoadState.error)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  sideInset,
                  LumaSpacing.xs,
                  sideInset,
                  LumaSpacing.xs,
                ),
                child: LumaBanner(
                  tone: LumaBannerTone.error,
                  title: '刷新失败，当前保留上次内容',
                  actionLabel: '重试',
                  onAction: controller.load,
                ),
              ),
            ),
          if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: sideInset),
                child: EmptyState(
                  icon: Icons.filter_alt_off_outlined,
                  title: '没有符合条件的作品',
                  message: '试试调整或清除当前筛选条件。',
                  action: LumaButton(
                    label: '清除筛选',
                    variant: LumaButtonVariant.secondary,
                    onPressed: () => setState(() {
                      _catalogFavoritesOnly[kind] = false;
                      _catalogSort[kind] = _CatalogSort.recent;
                    }),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                sideInset,
                LumaSpacing.sm,
                sideInset,
                LumaLayout.pagePaddingBottom,
              ),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final columns = LumaLayout.posterColumns(
                    constraints.crossAxisExtent,
                  ).clamp(2, 6);
                  final cellWidth =
                      (constraints.crossAxisExtent -
                          LumaSpacing.md * (columns - 1)) /
                      columns;
                  return SliverGrid.builder(
                    itemCount: filtered.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: LumaSpacing.md,
                      mainAxisSpacing: LumaSpacing.lg,
                      mainAxisExtent:
                          cellWidth * 1.5 +
                          LumaSpacing.xs +
                          CatalogCard.textDetailsHeight(context),
                    ),
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final heroTag = CatalogCard.heroTagFor(
                        item,
                        scope: 'segment-${kind.name}',
                      );
                      return RepaintBoundary(
                        child: CatalogCard(
                          item: item,
                          heroTag: heroTag,
                          onTap: () =>
                              widget.onOpenCatalog(item, heroTag: heroTag),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildPersonalGridScroll(
    BuildContext context, {
    required double sideInset,
  }) {
    final personal = _ensurePersonalFull();
    final items = personal.visibleItems();
    final hasFilters = personal.hasExtraFilters;
    if (personal.hasMore &&
        !personal.isLoadingMore &&
        !personal.hasLoadMoreError &&
        personal.loadState == LoadState.ready) {
      _schedulePersonalFillCheck();
    }

    return CustomScrollView(
      key: const PageStorageKey('catalog-segment-personal'),
      controller: _scrollFor(_CatalogSegment.personal),
      physics: const AlwaysScrollableScrollPhysics(),
      cacheExtent: LumaLayout.scrollCacheExtent,
      slivers: [
        SliverToBoxAdapter(
          child: _PersonalSegmentFilterBar(
            sideInset: sideInset,
            status: personal.status,
            favoritesOnly: personal.favoritesOnly,
            sort: personal.sort,
            onStatusChanged: (status) => personal.applyFilters(
              LibraryFilters(
                status: status,
                favoritesOnly: personal.favoritesOnly,
              ),
            ),
            onToggleFavorites: () => personal.applyFilters(
              LibraryFilters(
                status: personal.status,
                favoritesOnly: !personal.favoritesOnly,
              ),
            ),
            onSortChanged: personal.setSort,
          ),
        ),
        if (items.isEmpty &&
            (!personal.hasStarted || personal.loadState == LoadState.loading))
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              sideInset,
              LumaSpacing.md,
              sideInset,
              LumaLayout.pagePaddingBottom,
            ),
            sliver: const SliverToBoxAdapter(
              child: MediaGridSkeleton(items: 6),
            ),
          )
        else if (items.isEmpty && personal.loadState == LoadState.error)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: sideInset),
              child: ErrorState(onRetry: personal.refresh),
            ),
          )
        else if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: sideInset),
              child: hasFilters
                  ? EmptyState(
                      icon: Icons.filter_alt_off_outlined,
                      title: '没有匹配的视频',
                      message: '试试调整或清除当前筛选条件。',
                      action: LumaButton(
                        label: '清除筛选',
                        variant: LumaButtonVariant.secondary,
                        onPressed: personal.clearFilters,
                      ),
                    )
                  : const EmptyState(
                      icon: Icons.video_library_outlined,
                      title: '还没有个人视频',
                      message: '在设置中添加个人视频目录并重新扫描。',
                    ),
            ),
          )
        else ...[
          if (personal.isRefreshing)
            const SliverToBoxAdapter(
              child: LinearProgressIndicator(minHeight: 2),
            )
          else if (personal.loadState == LoadState.error)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  sideInset,
                  LumaSpacing.xs,
                  sideInset,
                  LumaSpacing.xs,
                ),
                child: LumaBanner(
                  tone: LumaBannerTone.error,
                  title: '刷新失败，当前保留上次内容',
                  actionLabel: '重试',
                  onAction: personal.refresh,
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              sideInset,
              LumaSpacing.sm,
              sideInset,
              LumaSpacing.lg,
            ),
            sliver: ResponsiveMediaSliverGrid(
              items: items,
              onTap: widget.onOpenPersonalMedia,
              onFavorite: (item) => context.toggleFavoriteWithFeedback(
                AppScope.of(context).media,
                item,
              ),
            ),
          ),
          if (personal.isLoadingMore)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(
                  top: LumaSpacing.xs,
                  bottom: LumaLayout.pagePaddingBottom,
                ),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.lumaSurfaces.accent,
                    ),
                  ),
                ),
              ),
            )
          else if (personal.hasLoadMoreError)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  sideInset,
                  0,
                  sideInset,
                  LumaLayout.pagePaddingBottom,
                ),
                child: LumaBanner(
                  tone: LumaBannerTone.error,
                  title: '加载更多失败',
                  actionLabel: '重试',
                  onAction: personal.loadMore,
                ),
              ),
            )
          else
            const SliverToBoxAdapter(
              child: SizedBox(height: LumaLayout.pagePaddingBottom),
            ),
        ],
      ],
    );
  }

  /// 基于当前已加载作品做本地筛选与排序，实时读取会话级收藏状态。
  List<CatalogItem> _filterAndSortCatalog(
    List<CatalogItem> source, {
    required _CatalogSort sort,
    required bool favoritesOnly,
  }) {
    final store = _catalogStore;
    final filtered = favoritesOnly
        ? source
              .where(
                (item) =>
                    store?.favoriteFor(item).favorite ?? item.favorite,
              )
              .toList()
        : List<CatalogItem>.of(source);
    switch (sort) {
      case _CatalogSort.recent:
        filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      case _CatalogSort.rating:
        filtered.sort((a, b) {
          final ratingDiff = (b.communityRating ?? -1).compareTo(
            a.communityRating ?? -1,
          );
          return ratingDiff != 0
              ? ratingDiff
              : b.updatedAt.compareTo(a.updatedAt);
        });
      case _CatalogSort.year:
        filtered.sort((a, b) {
          final yearDiff = (b.year ?? -1).compareTo(a.year ?? -1);
          return yearDiff != 0 ? yearDiff : b.updatedAt.compareTo(a.updatedAt);
        });
    }
    return filtered;
  }

  /// 导航动效结束后恢复屏外缓存，避免海报解码与胶囊位移争用帧预算。
  Future<void> _restoreScrollCacheAfter(Future<void> gate) async {
    await gate;
    if (!mounted || _entrySettled) return;
    setState(() => _entrySettled = true);
  }

  /// 电影未加载完时不落焦点，避免先停在页头按钮上。
  _CatalogEntry _entryTarget({
    required bool wantsEntry,
    required List<MediaItem> personalItems,
  }) {
    if (!wantsEntry || _entryFocused) return const _CatalogEntry();
    final movies = _movies!;
    final series = _series!;
    final personal = _personalVideos!;
    if (movies.items.isNotEmpty) {
      return _CatalogEntry(movieId: movies.items.first.id);
    }
    if (!_catalogSettled(movies)) return const _CatalogEntry();
    if (series.items.isNotEmpty) {
      return _CatalogEntry(seriesId: series.items.first.id);
    }
    if (!_catalogSettled(series)) return const _CatalogEntry();
    if (personalItems.isNotEmpty) {
      return _CatalogEntry(personalId: personalItems.first.id);
    }
    final personalSettled =
        personal.hasStarted &&
        personal.loadState != LoadState.loading &&
        personal.loadState != LoadState.idle;
    if (!personalSettled) return const _CatalogEntry();
    return const _CatalogEntry(header: true);
  }

  bool _catalogSettled(CatalogController controller) =>
      controller.hasStarted &&
      controller.state != CatalogLoadState.loading &&
      controller.state != CatalogLoadState.idle;

  void _completeEntryFocus() {
    if (_entryFocused) return;
    _entryFocused = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }
}

class _CatalogEntry {
  const _CatalogEntry({
    this.movieId,
    this.seriesId,
    this.personalId,
    this.header = false,
  });

  final String? movieId;
  final String? seriesId;
  final String? personalId;
  final bool header;
}
