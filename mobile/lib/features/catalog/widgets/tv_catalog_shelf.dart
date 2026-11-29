// TV 影视总览货架与个人视频预览网格：负责十英尺界面下的海报横滑货架、
// 个人视频六格预览、逐项 D-pad 焦点集合与分区标题，不持有业务数据状态。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../data/models/media_item.dart';
import '../../../shared/interaction/tv_focus_collection.dart';
import '../../../shared/layout/section_header.dart';
import '../../../shared/media/media_actions.dart';
import '../../../shared/media/media_card.dart';
import '../../../shared/media/tv_media_grid.dart';
import '../../../shared/states/skeleton.dart';
import '../catalog_controller.dart';
import 'catalog_card.dart';

/// TV 影视总览海报分区：按加载、错误、空态和就绪状态渲染十英尺横向货架。
class TvCatalogShelfSection extends StatelessWidget {
  /// 构建 TV 海报分区；[entryFocusId] 匹配到的首卡会在进入页签时接管焦点。
  const TvCatalogShelfSection({
    super.key,
    required this.title,
    required this.controller,
    required this.onOpenCatalog,
    required this.onOpenAll,
    this.entryFocusId,
    this.onEntryFocused,
  });

  final String title;
  final CatalogController controller;
  final CatalogOpenCallback onOpenCatalog;
  final ValueChanged<List<CatalogItem>> onOpenAll;
  final String? entryFocusId;
  final VoidCallback? onEntryFocused;

  @override
  Widget build(BuildContext context) {
    void openAll() =>
        onOpenAll(controller.items.take(12).toList(growable: false));
    if (controller.items.isEmpty &&
        controller.state == CatalogLoadState.error) {
      return TvCatalogSectionIssue(
        title: title,
        onRetry: controller.load,
        onOpenAll: openAll,
      );
    }
    if (controller.items.isEmpty &&
        controller.state != CatalogLoadState.ready) {
      return TvCatalogShelfPlaceholder(title: title, onOpenAll: openAll);
    }
    if (controller.items.isEmpty) {
      return TvCatalogSectionEmpty(title: title, onOpenAll: openAll);
    }
    return _TvCatalogShelfRow(
      title: title,
      items: controller.items,
      onOpenCatalog: onOpenCatalog,
      onOpenAll: openAll,
      loading: controller.state == CatalogLoadState.loading,
      hasError: controller.state == CatalogLoadState.error,
      onRetry: controller.load,
      entryFocusId: entryFocusId,
      onEntryFocused: onEntryFocused,
    );
  }
}

/// TV 分区标题栏：保留「查看全部」焦点入口以进入完整分类网格。
class TvCatalogSectionHeading extends StatelessWidget {
  const TvCatalogSectionHeading({
    super.key,
    required this.title,
    required this.onOpenAll,
  });

  final String title;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: LumaLayout.pagePaddingH),
    child: SectionHeader(
      title: title,
      action: TextButton(
        onPressed: onOpenAll,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [Text('查看全部'), Icon(Icons.chevron_right_rounded)],
        ),
      ),
    ),
  );
}

/// TV 货架初始加载骨架占位，保持与十英尺海报行相同的高度。
class TvCatalogShelfPlaceholder extends StatelessWidget {
  const TvCatalogShelfPlaceholder({
    super.key,
    required this.title,
    required this.onOpenAll,
  });

  final String title;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    const cardWidth = LumaTvLayout.posterMinWidth + 24;
    return Padding(
      padding: const EdgeInsets.only(top: LumaSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TvCatalogSectionHeading(title: title, onOpenAll: onOpenAll),
          const SizedBox(height: LumaSpacing.md),
          SizedBox(
            height:
                cardWidth * 1.5 +
                LumaSpacing.xs +
                CatalogCard.textDetailsHeight(context),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(
                horizontal: LumaLayout.pagePaddingH,
              ),
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 8,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: LumaTvLayout.cardSpacing),
              itemBuilder: (_, _) => const SizedBox(
                width: cardWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(
                      height: cardWidth * 1.5,
                      radius: LumaRadii.large,
                    ),
                    SizedBox(height: 12),
                    SkeletonBox(height: 18, width: 136),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// TV 分区加载失败占位，提供遥控可聚焦的显式重试按钮。
class TvCatalogSectionIssue extends StatelessWidget {
  const TvCatalogSectionIssue({
    super.key,
    required this.title,
    required this.onRetry,
    required this.onOpenAll,
  });

  final String title;
  final VoidCallback onRetry;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: LumaSpacing.lg),
    child: Column(
      children: [
        TvCatalogSectionHeading(title: title, onOpenAll: onOpenAll),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = LumaLayout.posterShelfWidth(constraints.maxWidth);
            return SizedBox(
              height:
                  cardWidth * 1.5 +
                  LumaSpacing.xs +
                  CatalogCard.textDetailsHeight(context),
              child: Center(
                child: TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('加载失败，重试'),
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}

/// TV 分区空态占位。
class TvCatalogSectionEmpty extends StatelessWidget {
  const TvCatalogSectionEmpty({
    super.key,
    required this.title,
    required this.onOpenAll,
  });

  final String title;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: LumaSpacing.lg),
    child: Column(
      children: [
        TvCatalogSectionHeading(title: title, onOpenAll: onOpenAll),
        SizedBox(
          height: 108,
          child: Center(
            child: Text(
              '暂时没有$title',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// TV 已有内容刷新失败时的行内重试入口。
class TvCatalogRefreshErrorRetry extends StatelessWidget {
  const TvCatalogRefreshErrorRetry({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: LumaLayout.pagePaddingH),
      child: TextButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('刷新失败，当前保留上次内容'),
      ),
    ),
  );
}

class _TvCatalogShelfRow extends StatelessWidget {
  const _TvCatalogShelfRow({
    required this.title,
    required this.items,
    required this.onOpenCatalog,
    required this.onOpenAll,
    required this.loading,
    required this.hasError,
    required this.onRetry,
    this.entryFocusId,
    this.onEntryFocused,
  });

  final String title;
  final List<CatalogItem> items;
  final CatalogOpenCallback onOpenCatalog;
  final VoidCallback onOpenAll;
  final bool loading;
  final bool hasError;
  final VoidCallback onRetry;
  final String? entryFocusId;
  final VoidCallback? onEntryFocused;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: LumaSpacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TvCatalogSectionHeading(title: title, onOpenAll: onOpenAll),
        if (loading)
          const Padding(
            padding: EdgeInsets.only(top: LumaSpacing.xs),
            child: LinearProgressIndicator(minHeight: 2),
          )
        else if (hasError)
          TvCatalogRefreshErrorRetry(onRetry: onRetry),
        const SizedBox(height: LumaSpacing.md),
        _TvCatalogShelf(
          items: items,
          onOpenCatalog: onOpenCatalog,
          entryFocusId: entryFocusId,
          onEntryFocused: onEntryFocused,
        ),
      ],
    ),
  );
}

/// TV 海报货架：大卡宽、逐项 D-pad 焦点与离屏滚动交接。
class _TvCatalogShelf extends StatefulWidget {
  const _TvCatalogShelf({
    required this.items,
    required this.onOpenCatalog,
    this.entryFocusId,
    this.onEntryFocused,
  });

  final List<CatalogItem> items;
  final CatalogOpenCallback onOpenCatalog;
  final String? entryFocusId;
  final VoidCallback? onEntryFocused;

  @override
  State<_TvCatalogShelf> createState() => _TvCatalogShelfState();
}

class _TvCatalogShelfState extends State<_TvCatalogShelf> {
  final _scroll = ScrollController();
  TvListReveal? _reveal;
  List<String>? _ids;
  Map<String, int> _itemIndices = const {};

  /// 540dp 电视画布上，海报加标题必须能完整落在首屏。
  static const _cardWidth = 140.0;

  @override
  void didUpdateWidget(_TvCatalogShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 数据刷新后重建 id 表；集合以列表同一性判断数据变化。
    if (!identical(oldWidget.items, widget.items)) _ids = null;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reveal = _reveal ??= TvListReveal.linear(
      controller: _scroll,
      stepExtent: _cardWidth + LumaTvLayout.cardSpacing,
    );
    var ids = _ids;
    if (ids == null) {
      ids = [for (final item in widget.items.take(12)) item.id];
      _ids = ids;
      _itemIndices = {
        for (var index = 0; index < ids.length; index++) ids[index]: index,
      };
    }
    return TvFocusCollection(
      itemIds: ids,
      axis: Axis.horizontal,
      columns: 1,
      revealIndex: reveal.revealIndex,
      child: SizedBox(
        height:
            _cardWidth * 1.5 +
            MediaCard.textDetailsHeight(context, titleLines: 1),
        child: ListView.separated(
          controller: _scroll,
          padding: const EdgeInsets.symmetric(
            horizontal: LumaLayout.pagePaddingH,
          ),
          scrollDirection: Axis.horizontal,
          itemCount: ids.length,
          findItemIndexCallback: (key) =>
              key is ValueKey<String> ? _itemIndices[key.value] : null,
          separatorBuilder: (_, _) =>
              const SizedBox(width: LumaTvLayout.cardSpacing),
          itemBuilder: (context, index) {
            final item = widget.items[index];
            final captureEntry = widget.entryFocusId == item.id;
            return SizedBox(
              key: ValueKey(item.id),
              width: _cardWidth,
              child: CatalogCard(
                item: item,
                // TV 不使用 Hero；路由侧会再次丢弃标签。
                focusId: item.id,
                autofocus: captureEntry,
                focusBorderWidth: LumaTvLayout.focusStroke,
                onTap: () => widget.onOpenCatalog(item),
                onFocusChange: (focused) {
                  if (!focused) return;
                  reveal.track(index);
                  if (captureEntry) widget.onEntryFocused?.call();
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// TV 个人视频预览网格：盒式自持焦点集合，滚动基准用页面纵向滚动。
/// 固定六项（SliverToBoxAdapter 常驻构建），不与货架集合嵌套。
class TvPersonalPreviewGrid extends StatefulWidget {
  const TvPersonalPreviewGrid({
    super.key,
    required this.items,
    required this.onOpenPersonalMedia,
    required this.scrollController,
    this.entryFocusId,
    this.onEntryFocused,
  });

  final List<MediaItem> items;
  final MediaOpenCallback onOpenPersonalMedia;
  final ScrollController scrollController;
  final String? entryFocusId;
  final VoidCallback? onEntryFocused;

  @override
  State<TvPersonalPreviewGrid> createState() => _TvPersonalPreviewGridState();
}

class _TvPersonalPreviewGridState extends State<TvPersonalPreviewGrid> {
  TvGridReveal? _reveal;
  List<String>? _ids;

  @override
  void didUpdateWidget(TvPersonalPreviewGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 数据刷新后重建 id 表；集合以列表同一性判断数据变化。
    if (!identical(oldWidget.items, widget.items)) _ids = null;
  }

  @override
  Widget build(BuildContext context) {
    final reveal = _reveal ??= TvGridReveal(
      controller: widget.scrollController,
    );
    final ids = _ids ??= [for (final item in widget.items) item.id];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = const TvMediaGridGeometry().columnsFor(
          constraints.maxWidth,
        );
        return TvFocusCollection(
          itemIds: ids,
          axis: Axis.vertical,
          columns: columns,
          revealIndex: reveal.revealIndex,
          child: TvMediaGrid(
            items: widget.items,
            onTap: widget.onOpenPersonalMedia,
            reveal: reveal,
            entryFocusId: widget.entryFocusId,
            onEntryFocused: widget.onEntryFocused,
          ),
        );
      },
    );
  }
}
