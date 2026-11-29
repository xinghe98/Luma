// 影视页普通端货架与筛选条组件：提供 2:3 作品横向货架、16:9 个人视频横向货架、
// 宽屏翻页按钮及各分段的轻量胶囊筛选条，均使用 Luma* 原语并遵守统一限宽留白。
part of '../catalog_page.dart';

class _CatalogShelfSection extends StatelessWidget {
  const _CatalogShelfSection({
    super.key,
    required this.title,
    required this.controller,
    required this.sideInset,
    required this.onOpenCatalog,
    required this.onOpenAll,
  });

  final String title;
  final CatalogController controller;
  final double sideInset;
  final CatalogOpenCallback onOpenCatalog;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    if (controller.items.isEmpty &&
        controller.state == CatalogLoadState.error) {
      return _CatalogSectionIssue(
        title: title,
        sideInset: sideInset,
        onRetry: controller.load,
        onOpenAll: onOpenAll,
      );
    }
    if (controller.items.isEmpty &&
        controller.state != CatalogLoadState.ready) {
      return _CatalogShelfPlaceholder(
        title: title,
        sideInset: sideInset,
        onOpenAll: onOpenAll,
      );
    }
    if (controller.items.isEmpty) {
      return _CatalogSectionEmpty(
        title: title,
        sideInset: sideInset,
        onOpenAll: onOpenAll,
      );
    }
    return _CatalogShelf(
      title: title,
      items: controller.items,
      sideInset: sideInset,
      onOpenCatalog: onOpenCatalog,
      onOpenAll: onOpenAll,
      loading: controller.state == CatalogLoadState.loading,
      hasError: controller.state == CatalogLoadState.error,
      onRetry: controller.load,
    );
  }
}

class _CatalogShelfPlaceholder extends StatelessWidget {
  const _CatalogShelfPlaceholder({
    required this.title,
    required this.sideInset,
    required this.onOpenAll,
  });

  final String title;
  final double sideInset;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: LumaSpacing.lg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = LumaLayout.posterShelfWidth(constraints.maxWidth);
          final shelfHeight =
              cardWidth * 1.5 +
              LumaSpacing.xs +
              CatalogCard.textDetailsHeight(context);
          final visibleCards = (constraints.maxWidth / cardWidth).ceil().clamp(
            2,
            8,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: sideInset),
                child: LumaSection(
                  title: title,
                  seeAllLabel: '全部',
                  onSeeAll: onOpenAll,
                ),
              ),
              const SizedBox(height: LumaSpacing.sm),
              SizedBox(
                height: shelfHeight,
                child: ListView.separated(
                  padding: EdgeInsets.symmetric(horizontal: sideInset),
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visibleCards,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: LumaSpacing.md),
                  itemBuilder: (_, _) => SizedBox(
                    width: cardWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(
                          height: cardWidth * 1.5,
                          radius: LumaRadii.poster,
                        ),
                        const SizedBox(height: LumaSpacing.xs),
                        const SkeletonBox(height: 16, width: 96),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CatalogSectionIssue extends StatelessWidget {
  const _CatalogSectionIssue({
    required this.title,
    required this.sideInset,
    required this.onRetry,
    required this.onOpenAll,
  });

  final String title;
  final double sideInset;
  final VoidCallback onRetry;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: LumaSpacing.lg),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: sideInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LumaSection(title: title, seeAllLabel: '全部', onSeeAll: onOpenAll),
          const SizedBox(height: LumaSpacing.sm),
          LumaBanner(
            tone: LumaBannerTone.error,
            title: '加载失败',
            message: '无法获取$title列表，请检查网络后重试。',
            actionLabel: '重试',
            onAction: onRetry,
          ),
        ],
      ),
    ),
  );
}

class _CatalogSectionEmpty extends StatelessWidget {
  const _CatalogSectionEmpty({
    required this.title,
    required this.sideInset,
    required this.onOpenAll,
  });

  final String title;
  final double sideInset;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: LumaSpacing.lg),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: sideInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LumaSection(title: title, seeAllLabel: '全部', onSeeAll: onOpenAll),
          SizedBox(
            height: 88,
            child: Center(
              child: Text(
                '暂时没有$title',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.lumaSurfaces.muted,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CatalogShelf extends StatefulWidget {
  const _CatalogShelf({
    required this.title,
    required this.items,
    required this.sideInset,
    required this.onOpenCatalog,
    required this.onOpenAll,
    required this.loading,
    required this.hasError,
    required this.onRetry,
  });

  final String title;
  final List<CatalogItem> items;
  final double sideInset;
  final CatalogOpenCallback onOpenCatalog;
  final VoidCallback onOpenAll;
  final bool loading;
  final bool hasError;
  final VoidCallback onRetry;

  @override
  State<_CatalogShelf> createState() => _CatalogShelfState();
}

class _CatalogShelfState extends State<_CatalogShelf> {
  final _scroll = ScrollController();
  bool _canScrollBack = false;
  bool _canScrollForward = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncScrollActions);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollActions());
  }

  @override
  void didUpdateWidget(_CatalogShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollActions());
    }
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

  /// 按当前可视宽度翻动货架，与首页媒体货架同一翻页比例。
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
    return Padding(
      padding: const EdgeInsets.only(top: LumaSpacing.lg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide =
              constraints.maxWidth >= LumaLayout.navigationRailBreakpoint;
          final pageable = _canScrollBack || _canScrollForward;
          final cardWidth = LumaLayout.posterShelfWidth(constraints.maxWidth);
          final shelfHeight =
              cardWidth * 1.5 +
              LumaSpacing.xs +
              CatalogCard.textDetailsHeight(context);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.sideInset),
                child: LumaSection(
                  title: widget.title,
                  seeAllLabel: '全部',
                  onSeeAll: wide && pageable ? null : widget.onOpenAll,
                  trailing: wide && pageable
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ShelfPagingControls(
                              canBack: _canScrollBack,
                              canForward: _canScrollForward,
                              onBack: () => _scrollBy(-1),
                              onForward: () => _scrollBy(1),
                            ),
                            const SizedBox(width: LumaSpacing.xs),
                            _ShelfSeeAllLink(onSeeAll: widget.onOpenAll),
                          ],
                        )
                      : null,
                ),
              ),
              if (widget.loading)
                const Padding(
                  padding: EdgeInsets.only(top: LumaSpacing.xs),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              else if (widget.hasError)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    widget.sideInset,
                    LumaSpacing.xs,
                    widget.sideInset,
                    0,
                  ),
                  child: LumaBanner(
                    tone: LumaBannerTone.error,
                    title: '刷新失败，当前保留上次内容',
                    actionLabel: '重试',
                    onAction: widget.onRetry,
                  ),
                ),
              const SizedBox(height: LumaSpacing.sm),
              RepaintBoundary(
                child: CallbackShortcuts(
                  bindings: <ShortcutActivator, VoidCallback>{
                    const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                        _scrollBy(-1),
                    const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                        _scrollBy(1),
                  },
                  child: SizedBox(
                    height: shelfHeight,
                    child: NotificationListener<ScrollMetricsNotification>(
                      onNotification: (_) {
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _syncScrollActions(),
                        );
                        return false;
                      },
                      child: ListView.separated(
                        controller: _scroll,
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.sideInset,
                        ),
                        scrollDirection: Axis.horizontal,
                        itemCount: widget.items.length.clamp(0, 12),
                        separatorBuilder: (_, _) =>
                            const SizedBox(width: LumaSpacing.md),
                        itemBuilder: (context, index) {
                          final item = widget.items[index];
                          final heroTag = CatalogCard.heroTagFor(item);
                          return SizedBox(
                            width: cardWidth,
                            child: CatalogCard(
                              item: item,
                              heroTag: heroTag,
                              onTap: () =>
                                  widget.onOpenCatalog(item, heroTag: heroTag),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 普通端影视总览中的个人视频 16:9 横向货架，与电影/电视剧货架保持统一的横滑韵律。
class _PersonalVideoShelfSection extends StatelessWidget {
  const _PersonalVideoShelfSection({
    super.key,
    required this.controller,
    required this.items,
    required this.sideInset,
    required this.onOpenPersonalMedia,
    required this.onFavorite,
    required this.onOpenAll,
  });

  final LibraryController controller;
  final List<MediaItem> items;
  final double sideInset;
  final MediaOpenCallback onOpenPersonalMedia;
  final ValueChanged<MediaItem> onFavorite;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty &&
        (!controller.hasStarted || controller.loadState == LoadState.loading)) {
      return _PersonalShelfPlaceholder(
        sideInset: sideInset,
        onOpenAll: onOpenAll,
      );
    }
    if (items.isEmpty && controller.loadState == LoadState.error) {
      return _CatalogSectionIssue(
        title: '个人视频',
        sideInset: sideInset,
        onRetry: controller.refresh,
        onOpenAll: onOpenAll,
      );
    }
    if (items.isEmpty) {
      return _CatalogSectionEmpty(
        title: '个人视频',
        sideInset: sideInset,
        onOpenAll: onOpenAll,
      );
    }
    return _PersonalVideoShelf(
      items: items,
      sideInset: sideInset,
      loading: controller.loadState == LoadState.loading,
      hasError: controller.loadState == LoadState.error,
      onRetry: controller.refresh,
      onOpenPersonalMedia: onOpenPersonalMedia,
      onFavorite: onFavorite,
      onOpenAll: onOpenAll,
    );
  }
}

class _PersonalShelfPlaceholder extends StatelessWidget {
  const _PersonalShelfPlaceholder({
    required this.sideInset,
    required this.onOpenAll,
  });

  final double sideInset;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final detailsHeight = MediaCard.textDetailsHeight(context, titleLines: 1);
    return Padding(
      padding: const EdgeInsets.only(top: LumaSpacing.lg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = _personalShelfCardWidth(constraints.maxWidth);
          final height = MediaCard.heightForWidth(
            cardWidth,
            detailsHeight: detailsHeight,
          );
          final count = (constraints.maxWidth / cardWidth).ceil().clamp(2, 6);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: sideInset),
                child: LumaSection(
                  title: '个人视频',
                  seeAllLabel: '全部',
                  onSeeAll: onOpenAll,
                ),
              ),
              const SizedBox(height: LumaSpacing.sm),
              SizedBox(
                height: height,
                child: ListView.separated(
                  padding: EdgeInsets.symmetric(horizontal: sideInset),
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: count,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: LumaSpacing.md),
                  itemBuilder: (_, _) => SizedBox(
                    width: cardWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: const SkeletonBox(
                            height: double.infinity,
                            radius: LumaRadii.cover,
                          ),
                        ),
                        const SizedBox(height: LumaSpacing.xs),
                        const SkeletonBox(height: 16, width: 120),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PersonalVideoShelf extends StatefulWidget {
  const _PersonalVideoShelf({
    required this.items,
    required this.sideInset,
    required this.loading,
    required this.hasError,
    required this.onRetry,
    required this.onOpenPersonalMedia,
    required this.onFavorite,
    required this.onOpenAll,
  });

  final List<MediaItem> items;
  final double sideInset;
  final bool loading;
  final bool hasError;
  final VoidCallback onRetry;
  final MediaOpenCallback onOpenPersonalMedia;
  final ValueChanged<MediaItem> onFavorite;
  final VoidCallback onOpenAll;

  @override
  State<_PersonalVideoShelf> createState() => _PersonalVideoShelfState();
}

class _PersonalVideoShelfState extends State<_PersonalVideoShelf> {
  final _scroll = ScrollController();
  bool _canScrollBack = false;
  bool _canScrollForward = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncScrollActions);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollActions());
  }

  @override
  void didUpdateWidget(_PersonalVideoShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollActions());
    }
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
    final detailsHeight = MediaCard.textDetailsHeight(context, titleLines: 1);
    return Padding(
      padding: const EdgeInsets.only(top: LumaSpacing.lg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide =
              constraints.maxWidth >= LumaLayout.navigationRailBreakpoint;
          final pageable = _canScrollBack || _canScrollForward;
          final cardWidth = _personalShelfCardWidth(constraints.maxWidth);
          final height = MediaCard.heightForWidth(
            cardWidth,
            detailsHeight: detailsHeight,
          );
          final previewItems = widget.items.take(12).toList(growable: false);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.sideInset),
                child: LumaSection(
                  title: '个人视频',
                  seeAllLabel: '全部',
                  onSeeAll: wide && pageable ? null : widget.onOpenAll,
                  trailing: wide && pageable
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ShelfPagingControls(
                              canBack: _canScrollBack,
                              canForward: _canScrollForward,
                              onBack: () => _scrollBy(-1),
                              onForward: () => _scrollBy(1),
                            ),
                            const SizedBox(width: LumaSpacing.xs),
                            _ShelfSeeAllLink(onSeeAll: widget.onOpenAll),
                          ],
                        )
                      : null,
                ),
              ),
              if (widget.loading)
                const Padding(
                  padding: EdgeInsets.only(top: LumaSpacing.xs),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              else if (widget.hasError)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    widget.sideInset,
                    LumaSpacing.xs,
                    widget.sideInset,
                    0,
                  ),
                  child: LumaBanner(
                    tone: LumaBannerTone.error,
                    title: '刷新失败，当前保留上次内容',
                    actionLabel: '重试',
                    onAction: widget.onRetry,
                  ),
                ),
              const SizedBox(height: LumaSpacing.sm),
              RepaintBoundary(
                child: CallbackShortcuts(
                  bindings: <ShortcutActivator, VoidCallback>{
                    const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                        _scrollBy(-1),
                    const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                        _scrollBy(1),
                  },
                  child: SizedBox(
                    height: height,
                    child: NotificationListener<ScrollMetricsNotification>(
                      onNotification: (_) {
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _syncScrollActions(),
                        );
                        return false;
                      },
                      child: ListView.separated(
                        controller: _scroll,
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.sideInset,
                        ),
                        scrollDirection: Axis.horizontal,
                        itemCount: previewItems.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(width: LumaSpacing.md),
                        itemBuilder: (context, index) {
                          final item = previewItems[index];
                          return SizedBox(
                            width: cardWidth,
                            child: MediaCard(
                              item: item,
                              compact: true,
                              onTap: () => widget.onOpenPersonalMedia(item),
                              onFavorite: () => widget.onFavorite(item),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

double _personalShelfCardWidth(double availableWidth) {
  if (availableWidth < LumaLayout.navigationRailBreakpoint) {
    return LumaLayout.horizontalCardWidth;
  }
  final contentWidth = LumaPageMetrics.contentWidth(
    availableWidth,
    maxWidth: LumaLayout.contentMaxWidth,
  );
  final columns = LumaLayout.gridColumns(contentWidth);
  return (contentWidth - (columns - 1) * LumaSpacing.md) / columns;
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

class _ShelfSeeAllLink extends StatelessWidget {
  const _ShelfSeeAllLink({required this.onSeeAll});

  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return LumaFocusableSurface(
      label: '全部',
      onActivate: onSeeAll,
      borderRadius: BorderRadius.circular(LumaRadii.small),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: LumaLayout.minTapTarget,
          minHeight: LumaLayout.minTapTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LumaSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '全部',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: surfaces.muted,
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
    );
  }
}

/// 电影与电视剧分段顶部的轻量排序和收藏筛选胶囊条。
class _CatalogSegmentFilterBar extends StatelessWidget {
  const _CatalogSegmentFilterBar({
    required this.sideInset,
    required this.sort,
    required this.favoritesOnly,
    required this.onSortChanged,
    required this.onToggleFavorites,
  });

  final double sideInset;
  final _CatalogSort sort;
  final bool favoritesOnly;
  final ValueChanged<_CatalogSort> onSortChanged;
  final VoidCallback onToggleFavorites;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(
        sideInset,
        LumaSpacing.xs,
        sideInset,
        LumaSpacing.xs,
      ),
      child: Row(
        children: [
          for (final option in _CatalogSort.values) ...[
            LumaPill(
              label: option.label,
              selected: option == sort,
              onTap: () => onSortChanged(option),
            ),
            const SizedBox(width: LumaSpacing.xs),
          ],
          LumaPill(
            label: '仅看收藏',
            icon: favoritesOnly
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            selected: favoritesOnly,
            accentSelected: true,
            onTap: onToggleFavorites,
          ),
        ],
      ),
    );
  }
}

/// 个人视频分段顶部的观看状态、收藏筛选与排序菜单条。
class _PersonalSegmentFilterBar extends StatelessWidget {
  const _PersonalSegmentFilterBar({
    required this.sideInset,
    required this.status,
    required this.favoritesOnly,
    required this.sort,
    required this.onStatusChanged,
    required this.onToggleFavorites,
    required this.onSortChanged,
  });

  final double sideInset;
  final WatchStatus? status;
  final bool favoritesOnly;
  final MediaSort sort;
  final ValueChanged<WatchStatus?> onStatusChanged;
  final VoidCallback onToggleFavorites;
  final ValueChanged<MediaSort> onSortChanged;

  static const _statusOptions = <(WatchStatus?, String)>[
    (null, '全部'),
    (WatchStatus.unwatched, '未看'),
    (WatchStatus.watching, '观看中'),
    (WatchStatus.watched, '已看'),
  ];

  static String _sortLabel(MediaSort value) => switch (value) {
    MediaSort.newest => '最新添加',
    MediaSort.title => '按名称',
    MediaSort.duration => '按时长',
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(
        sideInset,
        LumaSpacing.xs,
        sideInset,
        LumaSpacing.xs,
      ),
      child: Row(
        children: [
          for (final (value, label) in _statusOptions) ...[
            LumaPill(
              label: label,
              selected: status == value,
              onTap: () => onStatusChanged(value),
            ),
            const SizedBox(width: LumaSpacing.xs),
          ],
          LumaPill(
            label: '仅看收藏',
            icon: favoritesOnly
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            selected: favoritesOnly,
            accentSelected: true,
            onTap: onToggleFavorites,
          ),
          const SizedBox(width: LumaSpacing.xs),
          LumaMenuButton<MediaSort>(
            tooltip: '排序方式',
            sheetTitle: '排序方式',
            onSelected: onSortChanged,
            items: [
              for (final option in MediaSort.values)
                LumaMenuItem<MediaSort>(
                  value: option,
                  label: _sortLabel(option),
                  selected: option == sort,
                ),
            ],
            builder: (context, openMenu) => LumaPill(
              label: _sortLabel(sort),
              trailingIcon: Icons.keyboard_arrow_down_rounded,
              elevated: true,
              onTap: openMenu,
            ),
          ),
        ],
      ),
    );
  }
}
