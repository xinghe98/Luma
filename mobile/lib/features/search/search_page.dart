// 跨品类搜索页：负责搜索控制器生命周期、跨页标签请求消费、无限滚动补页与 TV 提交焦点交接。
// 普通端采用无顶栏 LumaPage 骨架、居中胶囊搜索栏与目录+媒体并行分组结果；
// TV 端保持 TvTextFieldGate、TvFocusCollection 与单组媒体结果网格不变。
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_navigation.dart';
import '../../app/app_scope.dart';
import '../../app/controllers/media_controller.dart';
import '../../core/extensions.dart';
import '../../core/theme.dart';
import '../../shared/interaction/tv_focus_collection.dart';
import '../../shared/media/media_actions.dart';
import '../../shared/media/tv_media_grid.dart';
import '../../shared/ui/luma_ui.dart';
import '../catalog/widgets/catalog_card.dart';
import '../shell/search_return_scope.dart';
import '../shell/widgets/tv_field_gate.dart';
import 'search_controller.dart' as feature;
import 'search_request.dart';
import 'widgets/recent_searches.dart';
import 'widgets/search_filters.dart';
import 'widgets/search_input.dart';
import 'widgets/search_results.dart';

/// 轻影全站搜索页，支持同时检索影视作品、视频与照片以及按标签过滤。
class SearchPage extends StatefulWidget {
  /// 创建搜索页；[onOpenCatalog] 可选，未提供时在具备路由上下文时默认打开作品详情。
  const SearchPage({
    super.key,
    required this.onOpenMedia,
    this.onOpenCatalog,
  });

  final MediaOpenCallback onOpenMedia;
  final CatalogOpenCallback? onOpenCatalog;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage>
    with AutomaticKeepAliveClientMixin<SearchPage> {
  static const double _searchBarMaxWidth = 720.0;

  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _resultsKey = GlobalKey();
  FocusNode? _searchFocusField;

  /// TV：输入框节点不参与方向遍历，浏览焦点在 TvTextFieldGate 闸门上，
  /// OK 才进入编辑并弹出 IME；普通端节点保持默认遍历行为。
  FocusNode get _searchFocus => _searchFocusField ??= FocusNode(
    debugLabel: 'search-input',
    skipTraversal: AppScope.of(context).deviceProfile.isTelevision,
  );

  /// TV：提交查询后聚焦首个结果；普通端不使用。
  final _firstResultFocus = FocusNode(debugLabel: 'tv-first-result');
  (String, Object?, String?)? _pendingResultFocus;
  int _submissionGeneration = 0;

  /// TV 网格的滚动基准与稳定 id 表。
  TvGridReveal? _tvReveal;
  List<String>? _tvItemIds;
  bool _loadMoreCheckScheduled = false;

  feature.SearchController? _controller;

  /// 跨页面搜索意图来源；非空时由本页消费并置回 null。
  ValueNotifier<SearchRequest?>? _searchRequest;

  TvGridReveal get _tvRevealSafe =>
      _tvReveal ??= TvGridReveal(controller: _scroll);

  void _invalidateTvIds() => _tvItemIds = null;

  List<String> get _tvIds {
    var ids = _tvItemIds;
    final items = _controller?.results ?? const [];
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
    // 订阅路由可见性；离开即撤销提交意图，返回时不恢复旧焦点交接。
    if (ModalRoute.isCurrentOf(context) == false) {
      _pendingResultFocus = null;
      _submissionGeneration++;
    }
    if (_controller == null) {
      final dependencies = AppScope.of(context);
      final isTelevision = dependencies.deviceProfile.isTelevision;
      final controller = feature.SearchController(
        dependencies.media,
        catalog: isTelevision ? null : dependencies.catalog,
      );
      _controller = controller;
      controller.addListener(_onControllerChanged);
      controller.addListener(_invalidateTvIds);
    }
    final request = AppScope.of(context).searchRequest;
    if (!identical(request, _searchRequest)) {
      _searchRequest?.removeListener(_onSearchRequest);
      _searchRequest = request..addListener(_onSearchRequest);
      // 进入页面前已有待处理请求时立即消费；控制器已在上方创建，保证标签跳转直达结果。
      if (request.value != null) _onSearchRequest();
    }
  }

  /// 应用跨页面搜索请求：标签 id 走 tag 过滤，纯文本回填输入框并记为最近搜索。
  void _onSearchRequest() {
    final notifier = _searchRequest;
    final request = notifier?.value;
    final controller = _controller;
    if (request == null || controller == null) return;
    controller.clearCriteria();
    if (request.tagId != null) {
      _text.clear();
      controller.toggleTag(request.tagId!, request.label);
    } else {
      _text.value = TextEditingValue(
        text: request.label,
        selection: TextSelection.collapsed(offset: request.label.length),
      );
      controller.setQuery(request.label);
      controller.remember(request.label);
    }
    notifier?.value = null;
  }

  @override
  void dispose() {
    _searchRequest?.removeListener(_onSearchRequest);
    _text.dispose();
    _searchFocus.dispose();
    _firstResultFocus.dispose();
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _controller
      ?..removeListener(_onControllerChanged)
      ..removeListener(_invalidateTvIds)
      ..dispose();
    super.dispose();
  }

  /// 提交意图绑定查询条件；已完成的查询立即移交，后续输入取消旧意图。
  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null) return;
    _scheduleLoadMoreCheck();
    final pending = _pendingResultFocus;
    if (pending == null) return;
    final criteria = (controller.query, controller.type, controller.tagId);
    if (criteria != pending || controller.loadState == LoadState.error) {
      _pendingResultFocus = null;
      _submissionGeneration++;
      return;
    }
    if (controller.loadState != LoadState.ready) return;
    _pendingResultFocus = null;
    final generation = _submissionGeneration;
    if (controller.results.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_revealSubmittedResult(generation, pending));
    });
  }

  /// 先揭示结果再交接焦点；不依赖平台焦点高亮模式触发隐式滚动。
  Future<void> _revealSubmittedResult(
    int generation,
    (String, Object?, String?) criteria,
  ) async {
    if (!_isCurrentSubmission(generation, criteria)) return;
    if (_firstResultFocus.context == null) {
      final resultsContext = _resultsKey.currentContext;
      if (resultsContext == null) return;
      await Scrollable.ensureVisible(resultsContext);
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!_isCurrentSubmission(generation, criteria)) return;
    final target = _firstResultFocus.context;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(target);
    if (_isCurrentSubmission(generation, criteria)) {
      _firstResultFocus.requestFocus();
    }
  }

  bool _isCurrentSubmission(
    int generation,
    (String, Object?, String?) criteria,
  ) =>
      mounted &&
      generation == _submissionGeneration &&
      _controller!.query == criteria.$1 &&
      _controller!.type == criteria.$2 &&
      _controller!.tagId == criteria.$3 &&
      ModalRoute.of(context)?.isCurrent != false;

  /// 首屏未填满时在帧末补一次加载检查；守卫与滚动加载一致，
  /// 不重复请求，也不自动重试已出错的分页。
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
    if (controller == null ||
        !controller.hasMore ||
        controller.isLoadingMore ||
        controller.hasLoadMoreError) {
      return;
    }
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 720) {
      controller.loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final media = AppScope.of(context).media;
    final controller = _controller!;
    final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
    final returnScope = isTelevision
        ? null
        : SearchReturnScope.maybeOf(context);
    // 只听搜索控制器；标签变更由 controller 选择性转发。
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (isTelevision) {
          return _buildTelevisionPage(context, media, controller);
        }
        return _buildStandardPage(context, media, controller, returnScope);
      },
    );
  }

  Widget _buildStandardPage(
    BuildContext context,
    MediaController media,
    feature.SearchController controller,
    SearchReturnScope? returnScope,
  ) {
    final results = SearchResults(
      items: controller.results,
      hasCriteria: controller.hasCriteria,
      searchState: controller.loadState,
      scope: controller.scope,
      catalogItems: controller.catalogResults,
      catalogState: controller.catalogLoadState,
      showsCatalogSection: controller.showsCatalogSection,
      showsMediaSection: controller.showsMediaSection,
      isTagSuppressingCatalog: controller.isTagSuppressingCatalog,
      onOpenMedia: widget.onOpenMedia,
      onOpenCatalog: (item, {heroTag}) {
        final callback = widget.onOpenCatalog;
        if (callback != null) {
          callback(item, heroTag: heroTag);
          return;
        }
        if (GoRouter.maybeOf(context) != null) {
          context.openCatalogDetails(item, heroTag: heroTag);
        }
      },
      onFavorite: (item) => context.toggleFavoriteWithFeedback(media, item),
      onClear: _clearAll,
      onSearchRetry: controller.retryMedia,
      onCatalogRetry: controller.retryCatalog,
      hasMore: controller.hasMore,
      isLoadingMore: controller.isLoadingMore,
      hasLoadMoreError: controller.hasLoadMoreError,
      onLoadMoreRetry: controller.loadMore,
    );

    return LumaPage.slivers(
      scrollKey: const PageStorageKey('search-scroll'),
      controller: _scroll,
      cacheExtent: LumaLayout.scrollCacheExtent,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: LumaLayout.pagePaddingTop),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide =
                    constraints.maxWidth >=
                    LumaLayout.navigationRailBreakpoint -
                        LumaLayout.pagePaddingWideH * 2;
                final filtersAndRecent = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SearchFilters(
                      type: controller.type,
                      scope: controller.scope,
                      tagId: controller.tagId,
                      tags: controller.tags,
                      isTagSuppressingCatalog:
                          controller.isTagSuppressingCatalog,
                      onType: controller.setType,
                      onScope: controller.setScope,
                      onTag: controller.toggleTag,
                    ),
                    if (controller.showRecentSearches)
                      RecentSearches(
                        terms: controller.recent,
                        onSelect: _selectRecent,
                        onClear: controller.clearRecent,
                      ),
                  ],
                );
                Widget belowHeader = filtersAndRecent;
                if (wide) {
                  // 宽屏下让筛选条与最近搜索与上方居中搜索胶囊左右基准对齐。
                  final sideReserved = returnScope != null
                      ? (LumaLayout.minTapTarget + LumaSpacing.sm) * 2
                      : 0.0;
                  final alignedWidth = math.min(
                    _searchBarMaxWidth,
                    math.max(0.0, constraints.maxWidth - sideReserved),
                  );
                  belowHeader = Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: alignedWidth),
                      child: SizedBox(
                        width: double.infinity,
                        child: filtersAndRecent,
                      ),
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildStandardSearchHeader(
                      controller,
                      returnScope,
                      wide: wide,
                    ),
                    belowHeader,
                  ],
                );
              },
            ),
          ),
        ),
        SliverMainAxisGroup(key: _resultsKey, slivers: results.buildSlivers()),
      ],
    );
  }

  /// 普通端顶部搜索行：宽屏将 52dp 胶囊输入居中限宽 720dp，手机铺满可用宽度并保留返回按钮。
  Widget _buildStandardSearchHeader(
    feature.SearchController controller,
    SearchReturnScope? returnScope, {
    required bool wide,
  }) {
    final input = SearchInput(
      textController: _text,
      focusNode: _searchFocus,
      autofocus: true,
      clearTooltip: '清除搜索',
      onChanged: controller.setQuery,
      onSubmitted: _onSubmitted,
      onClear: _clearQuery,
    );

    if (returnScope == null) {
      if (!wide) return input;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _searchBarMaxWidth),
          child: input,
        ),
      );
    }
    final backButton = LumaIconButton(
      icon: Icons.arrow_back_rounded,
      variant: LumaIconButtonVariant.surface,
      tooltip: '返回',
      onPressed: returnScope.close,
    );
    if (!wide) {
      return Row(
        children: [
          backButton,
          const SizedBox(width: LumaSpacing.xs),
          Expanded(child: input),
        ],
      );
    }
    return Row(
      children: [
        backButton,
        const SizedBox(width: LumaSpacing.sm),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _searchBarMaxWidth),
              child: input,
            ),
          ),
        ),
        // 右侧对称占位，使宽屏下搜索胶囊与内容画布保持视觉居中。
        const SizedBox(width: LumaLayout.minTapTarget + LumaSpacing.sm),
      ],
    );
  }

  Widget _buildTelevisionPage(
    BuildContext context,
    MediaController media,
    feature.SearchController controller,
  ) {
    final results = SearchResults(
      items: controller.results,
      hasCriteria: controller.hasCriteria,
      searchState: controller.loadState,
      onOpenMedia: widget.onOpenMedia,
      onFavorite: (item) => context.toggleFavoriteWithFeedback(media, item),
      onClear: _clearAll,
      onSearchRetry: controller.retry,
      hasMore: controller.hasMore,
      isLoadingMore: controller.isLoadingMore,
      hasLoadMoreError: controller.hasLoadMoreError,
      onLoadMoreRetry: controller.loadMore,
      television: true,
      reveal: _tvRevealSafe,
      firstResultFocusNode: _firstResultFocus,
    );
    final scrollBody = CustomScrollView(
      key: const PageStorageKey('search-scroll'),
      controller: _scroll,
      cacheExtent: LumaLayout.scrollCacheExtent,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            LumaLayout.pagePaddingH,
            LumaSpacing.xs,
            LumaLayout.pagePaddingH,
            0,
          ),
          sliver: SliverList(
            delegate: SliverChildListDelegate.fixed([
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 24),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '搜索',
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                    ),
                    RecentSearches(
                      terms: controller.recent,
                      onSelect: _selectRecent,
                      onClear: controller.clearRecent,
                      television: true,
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TvTextFieldGate(
                      fieldFocusNode: _searchFocus,
                      builder: (context, gateFocused) => SearchInput(
                        textController: _text,
                        focusNode: _searchFocus,
                        autofocus: false,
                        television: gateFocused,
                        remoteLayout: true,
                        onChanged: controller.setQuery,
                        onSubmitted: _onSubmitted,
                        onClear: _clearQuery,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  LumaButton(
                    key: const ValueKey('tv-submit-search'),
                    label: '搜索',
                    icon: Icons.search_rounded,
                    size: LumaButtonSize.large,
                    focusBorderWidth: LumaTvLayout.focusStroke,
                    onPressed: () => _onSubmitted(_text.text),
                  ),
                  if (controller.hasCriteria) ...[
                    const SizedBox(width: 12),
                    LumaButton(
                      label: '清除',
                      variant: LumaButtonVariant.ghost,
                      size: LumaButtonSize.large,
                      focusBorderWidth: LumaTvLayout.focusStroke,
                      onPressed: _clearAll,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 20),
              SearchFilters(
                type: controller.type,
                tagId: controller.tagId,
                tags: controller.tags,
                onType: controller.setType,
                onTag: controller.toggleTag,
                television: true,
              ),
              const SizedBox(height: 24),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            LumaLayout.pagePaddingH,
            0,
            LumaLayout.pagePaddingH,
            LumaSpacing.xl,
          ),
          sliver: SliverMainAxisGroup(
            key: _resultsKey,
            slivers: results.buildSlivers(),
          ),
        ),
      ],
    );

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LumaTvLayout.contentMaxWidth,
          ),
          // TV 外层集合承担结果网格的方向移动与离屏滚动交接。
          child: LayoutBuilder(
            builder: (context, constraints) => TvFocusCollection(
              itemIds: _tvIds,
              axis: Axis.vertical,
              columns: const TvMediaGridGeometry().columnsFor(
                constraints.maxWidth - 2 * LumaLayout.pagePaddingH,
              ),
              revealIndex: _tvRevealSafe.revealIndex,
              child: scrollBody,
            ),
          ),
        ),
      ),
    );
  }

  /// 显式提交（IME Done/搜索键）才记录查询并把焦点移交首个结果；
  /// 防抖响应不改变焦点。
  void _onSubmitted(String term) {
    final controller = _controller!;
    if (AppScope.of(context).deviceProfile.isTelevision) {
      _submissionGeneration++;
      _pendingResultFocus = (
        controller.query,
        controller.type,
        controller.tagId,
      );
    }
    controller.remember(term);
    _onControllerChanged();
  }

  void _selectRecent(String term) {
    _text.value = TextEditingValue(
      text: term,
      selection: TextSelection.collapsed(offset: term.length),
    );
    _pendingResultFocus = null;
    _submissionGeneration++;
    _controller!.setQuery(term);
    _onSubmitted(term);
  }

  void _clearQuery() {
    _text.clear();
    _pendingResultFocus = null;
    _submissionGeneration++;
    _controller!.setQuery('');
  }

  void _clearAll() {
    _text.clear();
    _pendingResultFocus = null;
    _submissionGeneration++;
    _controller!.clearCriteria();
  }

  void _onScroll() {
    final controller = _controller;
    if (controller == null ||
        !controller.hasMore ||
        controller.isLoadingMore ||
        controller.hasLoadMoreError ||
        !_scroll.hasClients) {
      return;
    }
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 720) {
      controller.loadMore();
    }
  }
}
