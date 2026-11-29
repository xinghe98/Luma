// 搜索结果分组渲染组件：普通端按「影视作品（2:3 海报）」「视频（16:9）」「照片（1:1 方格）」分区展示，
// 并隔离目录与媒体错误状态；TV 端继续使用单组 TvMediaSliverGrid 与首项焦点交接。
// 与 LumaSection、LumaBanner、LumaButton、CatalogCard、MediaCard、ResponsiveMediaSliverGrid 协作。
import 'package:flutter/material.dart';

import '../../../app/controllers/media_controller.dart';
import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../data/models/media_item.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/media/media_actions.dart';
import '../../../shared/media/media_card.dart';
import '../../../shared/media/responsive_media_grid.dart';
import '../../../shared/media/tv_media_grid.dart';
import '../../../shared/states/empty_state.dart';
import '../../../shared/states/error_state.dart';
import '../../../shared/states/skeleton.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../catalog/widgets/catalog_card.dart';
import '../search_controller.dart';

/// 搜索结果区，以 sliver 形式嵌入外层 [CustomScrollView]。
class SearchResults extends StatelessWidget {
  /// 创建搜索结果区；目录相关参数均为可选，以兼容仅传媒体结果的调用方。
  const SearchResults({
    super.key,
    required this.items,
    required this.hasCriteria,
    required this.searchState,
    required this.onOpenMedia,
    required this.onFavorite,
    required this.onClear,
    required this.onSearchRetry,
    this.scope = SearchScope.all,
    this.catalogItems = const [],
    this.catalogState = LoadState.ready,
    this.showsCatalogSection = false,
    this.showsMediaSection = true,
    this.isTagSuppressingCatalog = false,
    this.onOpenCatalog,
    this.onCatalogRetry,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.hasLoadMoreError = false,
    this.onLoadMoreRetry,
    this.television = false,
    this.reveal,
    this.firstResultFocusNode,
  });

  final List<MediaItem> items;
  final bool hasCriteria;
  final LoadState searchState;
  final MediaOpenCallback onOpenMedia;
  final ValueChanged<MediaItem> onFavorite;
  final VoidCallback onClear;
  final VoidCallback onSearchRetry;

  /// 当前搜索范围，用于按分区语义展示加载与错误标题。
  final SearchScope scope;

  /// 命中的影视作品结果列表。
  final List<CatalogItem> catalogItems;

  /// 影视作品分区的独立加载状态。
  final LoadState catalogState;

  /// 是否启用影视作品分区。
  final bool showsCatalogSection;

  /// 是否启用视频与照片媒体分区。
  final bool showsMediaSection;

  /// 当前是否因标签过滤而跳过了影视作品检索。
  final bool isTagSuppressingCatalog;

  /// 点击影视作品海报卡片的回调。
  final CatalogOpenCallback? onOpenCatalog;

  /// 仅重试影视作品分区的回调；为空时回落至 [onSearchRetry]。
  final VoidCallback? onCatalogRetry;

  final bool hasMore;
  final bool isLoadingMore;
  final bool hasLoadMoreError;
  final VoidCallback? onLoadMoreRetry;

  /// TV 使用规则网格与逐项焦点；普通端按品类分组展示。
  final bool television;
  final TvGridReveal? reveal;

  /// TV 提交查询后聚焦首个结果。
  final FocusNode? firstResultFocusNode;

  /// 计算普通端 1:1 照片网格在指定宽度下的响应式列数（2–6 列）。
  static int photoColumnsForWidth(double width) => width >= 1100
      ? 6
      : width >= 900
      ? 5
      : width >= 660
      ? 4
      : width >= 440
      ? 3
      : 2;

  @override
  Widget build(BuildContext context) {
    // 单测或独立预览：无外层滚动时退化为局部滚动列表。
    return CustomScrollView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      slivers: buildSlivers(),
    );
  }

  /// 生成嵌入 [CustomScrollView] 的结果 sliver 列表。
  List<Widget> buildSlivers() {
    if (!hasCriteria) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: LumaSpacing.lg),
            child: EmptyState(
              title: television ? '想看什么？' : '开始搜索',
              message: television
                  ? '按确定键输入关键词，或选择视频、照片和标签。'
                  : '输入关键词，或切换范围与标签查找内容。',
              icon: Icons.search_rounded,
            ),
          ),
        ),
      ];
    }

    if (television) {
      return _buildTelevisionSlivers();
    }

    return _buildGroupedSlivers();
  }

  List<Widget> _buildTelevisionSlivers() {
    return [
      SliverToBoxAdapter(
        child: LumaSection(
          title: '搜索结果',
          subtitle: searchState == LoadState.loading
              ? items.isEmpty
                    ? '搜索中…'
                    : '正在更新，显示 ${items.length} 个项目'
              : hasMore
              ? '已显示 ${items.length} 个项目，继续滚动加载'
              : '${items.length} 个项目',
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.md)),
      ..._televisionBodySlivers(),
    ];
  }

  List<Widget> _televisionBodySlivers() {
    if (items.isNotEmpty) {
      return [
        if (searchState == LoadState.loading)
          const SliverToBoxAdapter(
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (searchState == LoadState.error)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: LumaSpacing.md),
              child: LumaBanner(
                tone: LumaBannerTone.error,
                title: '搜索更新失败',
                message: '当前仍显示上次成功加载的结果。',
                actionLabel: '重新搜索',
                onAction: onSearchRetry,
                focusBorderWidth: LumaTvLayout.focusStroke,
              ),
            ),
          ),
        TvMediaSliverGrid(
          items: items,
          onTap: onOpenMedia,
          reveal: reveal,
          firstItemFocusNode: firstResultFocusNode,
        ),
        ..._paginationFooterSlivers(
          focusBorderWidth: LumaTvLayout.focusStroke,
        ),
      ];
    }
    switch (searchState) {
      case LoadState.loading:
        return [const SliverToBoxAdapter(child: MediaGridSkeleton(items: 6))];
      case LoadState.error:
        return [SliverToBoxAdapter(child: ErrorState(onRetry: onSearchRetry))];
      case LoadState.idle:
      case LoadState.ready:
        return [
          SliverToBoxAdapter(
            child: EmptyState(
              title: '没有找到匹配内容',
              message: '换个关键词，或减少筛选条件后再试。',
              icon: Icons.search_off_rounded,
              action: LumaButton(
                label: '清除条件',
                variant: LumaButtonVariant.secondary,
                focusBorderWidth: LumaTvLayout.focusStroke,
                onPressed: onClear,
              ),
            ),
          ),
        ];
    }
  }

  List<Widget> _buildGroupedSlivers() {
    final videos = showsMediaSection
        ? items
              .where((item) => item.type == MediaType.video)
              .toList(growable: false)
        : const <MediaItem>[];
    final photos = showsMediaSection
        ? items
              .where((item) => item.type == MediaType.image)
              .toList(growable: false)
        : const <MediaItem>[];

    final catalogLoading =
        showsCatalogSection && catalogState == LoadState.loading;
    final catalogError = showsCatalogSection && catalogState == LoadState.error;
    final catalogHasItems = showsCatalogSection && catalogItems.isNotEmpty;
    final showCatalogBlock = catalogLoading || catalogError || catalogHasItems;

    final mediaLoading = showsMediaSection && searchState == LoadState.loading;
    final mediaError = showsMediaSection && searchState == LoadState.error;
    final mediaHasItems =
        showsMediaSection && (videos.isNotEmpty || photos.isNotEmpty);
    final mediaInitialLoading = mediaLoading && !mediaHasItems;
    final mediaInitialError = mediaError && !mediaHasItems;

    // 全部活跃分区均已完成且无错误、无结果时展示统一空态。
    if (!showCatalogBlock && !mediaLoading && !mediaError && !mediaHasItems) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: LumaSpacing.lg),
            child: EmptyState(
              title: '没有找到匹配内容',
              message: isTagSuppressingCatalog && !showsMediaSection
                  ? '标签仅筛选视频与照片，可切换到全部、视频或照片查看。'
                  : '换个关键词，或调整范围与标签后再试。',
              icon: Icons.search_off_rounded,
              action: LumaButton(
                label: '清除条件',
                variant: LumaButtonVariant.secondary,
                onPressed: onClear,
              ),
            ),
          ),
        ),
      ];
    }

    // 仅媒体分区生效且无旧结果失败时，沿用完整错误态以保留既有重试体验。
    if (!showCatalogBlock && mediaInitialError) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: LumaSpacing.lg),
            child: ErrorState(onRetry: onSearchRetry),
          ),
        ),
      ];
    }

    final slivers = <Widget>[];

    if (showCatalogBlock) {
      slivers.addAll(_buildCatalogSectionSlivers(
        loading: catalogLoading,
        hasError: catalogError,
      ));
    }

    if (mediaInitialLoading) {
      slivers.addAll([
        const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.lg)),
        SliverToBoxAdapter(
          child: LumaSection(title: _mediaFallbackTitle, subtitle: '搜索中…'),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.sm)),
        const SliverToBoxAdapter(child: MediaGridSkeleton(items: 6)),
      ]);
    } else if (mediaInitialError) {
      slivers.addAll([
        const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.lg)),
        SliverToBoxAdapter(child: LumaSection(title: _mediaFallbackTitle)),
        const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.sm)),
        SliverToBoxAdapter(
          child: LumaBanner(
            key: const ValueKey('search-media-error-banner'),
            tone: LumaBannerTone.error,
            title: '媒体搜索失败',
            message: '视频与照片暂时无法加载，已为你保留其他结果。',
            actionLabel: '重试',
            onAction: onSearchRetry,
          ),
        ),
      ]);
    } else if (mediaHasItems) {
      if (mediaLoading) {
        slivers.addAll([
          const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.md)),
          const SliverToBoxAdapter(
            child: LinearProgressIndicator(minHeight: 2),
          ),
        ]);
      }
      if (mediaError) {
        slivers.addAll([
          const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.md)),
          SliverToBoxAdapter(
            child: LumaBanner(
              key: const ValueKey('search-media-error-banner'),
              tone: LumaBannerTone.error,
              title: '搜索更新失败',
              message: '当前仍显示上次成功加载的结果。',
              actionLabel: '重试',
              onAction: onSearchRetry,
            ),
          ),
        ]);
      }
      if (videos.isNotEmpty) {
        slivers.addAll([
          const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.lg)),
          SliverToBoxAdapter(
            child: LumaSection(
              key: const ValueKey('search-video-section'),
              title: '视频',
              subtitle: '${videos.length} 个',
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.sm)),
          ResponsiveMediaSliverGrid(
            items: videos,
            heroTagPrefix: 'search-video',
            onTap: onOpenMedia,
            onFavorite: onFavorite,
          ),
        ]);
      }
      if (photos.isNotEmpty) {
        slivers.addAll([
          const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.lg)),
          SliverToBoxAdapter(
            child: LumaSection(
              key: const ValueKey('search-photo-section'),
              title: '照片',
              subtitle: '${photos.length} 张',
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.sm)),
          _SquarePhotoSliverGrid(
            items: photos,
            onTap: onOpenMedia,
            onFavorite: onFavorite,
          ),
        ]);
      }
      slivers.addAll(_paginationFooterSlivers());
    }

    return slivers;
  }

  String get _mediaFallbackTitle => switch (scope) {
    SearchScope.video => '视频',
    SearchScope.photo => '照片',
    SearchScope.all || SearchScope.catalog => '视频与照片',
  };

  List<Widget> _buildCatalogSectionSlivers({
    required bool loading,
    required bool hasError,
  }) {
    final retry = onCatalogRetry ?? onSearchRetry;
    final slivers = <Widget>[
      const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.lg)),
      SliverToBoxAdapter(
        child: LumaSection(
          key: const ValueKey('search-catalog-section'),
          title: '影视作品',
          subtitle: catalogItems.isNotEmpty
              ? '${catalogItems.length} 部'
              : loading
              ? '搜索中…'
              : null,
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.sm)),
    ];

    if (loading && catalogItems.isEmpty) {
      slivers.add(
        const SliverToBoxAdapter(child: PosterGridSkeleton(items: 4)),
      );
      return slivers;
    }

    if (hasError && catalogItems.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: LumaBanner(
            key: const ValueKey('search-catalog-error-banner'),
            tone: LumaBannerTone.error,
            title: '影视作品搜索失败',
            message: '影视目录暂时无法加载，请稍后重试。',
            actionLabel: '重试',
            onAction: retry,
          ),
        ),
      );
      return slivers;
    }

    if (loading) {
      slivers.addAll([
        const SliverToBoxAdapter(child: LinearProgressIndicator(minHeight: 2)),
        const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.sm)),
      ]);
    } else if (hasError) {
      slivers.addAll([
        SliverToBoxAdapter(
          child: LumaBanner(
            key: const ValueKey('search-catalog-error-banner'),
            tone: LumaBannerTone.error,
            title: '影视作品更新失败',
            message: '当前保留上次成功加载的结果。',
            actionLabel: '重试',
            onAction: retry,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.sm)),
      ]);
    }

    slivers.add(
      SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = LumaLayout.posterColumns(
            constraints.crossAxisExtent,
          ).clamp(2, 5);
          final cellWidth =
              (constraints.crossAxisExtent - LumaSpacing.md * (columns - 1)) /
              columns;
          final mainAxisExtent =
              cellWidth * 1.5 +
              LumaSpacing.xs +
              CatalogCard.textDetailsHeight(context);
          return SliverGrid.builder(
            itemCount: catalogItems.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: LumaSpacing.md,
              mainAxisSpacing: LumaSpacing.lg,
              mainAxisExtent: mainAxisExtent,
            ),
            itemBuilder: (context, index) {
              final item = catalogItems[index];
              final heroTag = CatalogCard.heroTagFor(item, scope: 'search');
              return RepaintBoundary(
                child: CatalogCard(
                  key: ValueKey('search-catalog-${item.id}'),
                  item: item,
                  heroTag: heroTag,
                  onTap: () => onOpenCatalog?.call(item, heroTag: heroTag),
                ),
              );
            },
          );
        },
      ),
    );
    return slivers;
  }

  List<Widget> _paginationFooterSlivers({double focusBorderWidth = 2}) {
    if (hasLoadMoreError) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: LumaSpacing.md),
            child: LumaBanner(
              tone: LumaBannerTone.error,
              title: '更多结果加载失败',
              message: '已加载的搜索结果不会丢失。',
              actionLabel: '重试下一页',
              onAction: onLoadMoreRetry ?? onSearchRetry,
              focusBorderWidth: focusBorderWidth,
            ),
          ),
        ),
      ];
    }
    if (isLoadingMore) {
      return [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(LumaSpacing.lg),
            child: Center(
              child: SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        ),
      ];
    }
    return [const SliverToBoxAdapter(child: SizedBox(height: LumaSpacing.lg))];
  }
}

/// 搜索照片分区使用的 1:1 方格媒体网格，按宽度在 2–6 列间自适应避免横版裁切失真。
class _SquarePhotoSliverGrid extends StatelessWidget {
  const _SquarePhotoSliverGrid({
    required this.items,
    required this.onTap,
    required this.onFavorite,
  });

  final List<MediaItem> items;
  final MediaOpenCallback onTap;
  final ValueChanged<MediaItem> onFavorite;

  @override
  Widget build(BuildContext context) {
    final detailsHeight = MediaCard.textDetailsHeight(context);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = SearchResults.photoColumnsForWidth(
          constraints.crossAxisExtent,
        );
        final cellWidth =
            (constraints.crossAxisExtent - LumaSpacing.md * (columns - 1)) /
            columns;
        return SliverGrid.builder(
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: LumaSpacing.md,
            mainAxisSpacing: LumaSpacing.lg,
            mainAxisExtent: cellWidth + detailsHeight,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            final heroTag = 'search-photo-${item.id}';
            return RepaintBoundary(
              child: MediaCard(
                key: ValueKey('search-photo-${item.id}'),
                item: item,
                aspectRatio: 1,
                heroTag: heroTag,
                onTap: () => onTap(item, heroTag: heroTag),
                onFavorite: () => onFavorite(item),
              ),
            );
          },
        );
      },
    );
  }
}
