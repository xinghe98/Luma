// 作品详情内容区负责组织首屏、可折叠简介、去重资料、演职员、多版本和分季剧集。
// 组件不持有网络或收藏状态，所有变化通过页面传入的不可变数据与回调完成；
// TV 端保持扁平跨季选集与焦点集合（长列表可遍历），纯文字长区域提供可聚焦滚动。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../shared/interaction/tv_focus_collection.dart';
import '../../../shared/media/tv_media_grid.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../details/widgets/tv_scrollable_detail_region.dart';
import 'catalog_detail_hero.dart';
import 'catalog_detail_sections.dart';

const _detailContentMaxWidth = 1200.0;
const _lazyEpisodeThreshold = 24;

/// 呈现已加载作品的可滚动详情内容，并保留页面传入的播放与收藏回调。
class CatalogDetailContent extends StatefulWidget {
  /// 组合详情首屏与资料区，并把可选海报标签传给首屏 Hero。
  const CatalogDetailContent({
    super.key,
    required this.item,
    this.heroTag,
    required this.loadDetailArtwork,
    required this.favorite,
    required this.savingFavorite,
    required this.onPlay,
    required this.onPlayFromStart,
    required this.onToggleFavorite,
    this.television = false,
  });

  final CatalogItem item;
  final String? heroTag;

  /// 为 false 时只复用轻量海报，避免路由过渡期间解码大背景图。
  final bool loadDetailArtwork;

  final bool favorite;
  final bool savingFavorite;
  final ValueChanged<String> onPlay;
  final ValueChanged<String> onPlayFromStart;
  final VoidCallback onToggleFavorite;

  /// TV：版本/选集接入焦点集合，长文字区域可聚焦滚动。
  final bool television;

  @override
  State<CatalogDetailContent> createState() => _CatalogDetailContentState();
}

class _CatalogDetailContentState extends State<CatalogDetailContent> {
  final _scroll = ScrollController();
  TvListReveal? _tvReveal;
  List<String>? _tvItemIds;
  final _versionKeys = <String, GlobalKey>{};
  int? _selectedSeason;

  // TV 布局与离屏揭示使用同一份当前字体几何。
  double _tvEpisodeRowExtent = 0;
  double _tvSeasonRowExtent = 0;

  @override
  void initState() {
    super.initState();
    _selectedSeason = _defaultSeasonFor(widget.item);
  }

  TvListReveal get _tvRevealSafe {
    if (_tvReveal != null) return _tvReveal!;
    _tvReveal = TvListReveal.offsets(
      controller: _scroll,
      offsetOf: _tvOffsetOf,
    );
    return _tvReveal!;
  }

  Future<void> _revealIndex(int index) async {
    if (widget.item.kind == CatalogKind.series) {
      await _tvRevealSafe.revealIndex(index);
      return;
    }
    final context = _versionKeys[_tvIds[index]]?.currentContext;
    if (context != null) {
      await Scrollable.ensureVisible(context, alignment: 0.5);
    }
  }

  /// 逻辑索引（仅可播放条目）到滚动内容的偏移：按行高表累计。
  double _tvOffsetOf(int index) {
    var offset = 0.0;
    var logical = 0;
    for (final row in _tvRows) {
      if (row is _SeasonHeadingRow) {
        offset += _tvSeasonRowExtent;
      } else {
        if (logical >= index) break;
        offset += _tvEpisodeRowExtent;
        logical++;
      }
    }
    return offset;
  }

  /// TV itemIds 与偏移表基于同一份行数据；条目变化时重建。
  List<_EpisodeListRow> get _tvRows {
    final item = widget.item;
    return item.kind == CatalogKind.series
        ? _episodeRows(item)
        : const <_EpisodeListRow>[];
  }

  List<String> get _tvIds {
    var ids = _tvItemIds;
    if (ids == null) {
      ids = widget.item.kind == CatalogKind.movie
          ? [for (final version in widget.item.versions) version.mediaId]
          : [
              for (final row in _tvRows)
                if (row is _EpisodeItemRow) row.episode.id,
            ];
      _tvItemIds = ids;
    }
    return ids;
  }

  @override
  void didUpdateWidget(CatalogDetailContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item != widget.item) {
      _tvItemIds = null;
      final ids = widget.item.versions
          .map((version) => version.mediaId)
          .toSet();
      _versionKeys.removeWhere((id, _) => !ids.contains(id));

      final grouped = _groupEpisodesBySeason(widget.item);
      if (oldWidget.item.id != widget.item.id ||
          _selectedSeason == null ||
          !grouped.containsKey(_selectedSeason)) {
        _selectedSeason = _defaultSeasonFor(widget.item);
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.television) {
      return _buildTelevisionContent(context);
    }
    return _buildStandardContent(context);
  }

  Widget _buildStandardContent(BuildContext context) {
    final item = widget.item;
    final surfaces = context.lumaSurfaces;
    final elevation = context.lumaElevation;
    final metadataNotes = _deduplicatedOriginAndRating(item);
    final showVersions =
        item.kind == CatalogKind.movie && item.versions.length > 1;
    final groupedSeasons = item.kind == CatalogKind.series
        ? _groupEpisodesBySeason(item)
        : const <int, List<CatalogEpisode>>{};
    final seasonNumbers = groupedSeasons.keys.toList(growable: false);
    final activeSeason = seasonNumbers.isEmpty
        ? null
        : (groupedSeasons.containsKey(_selectedSeason)
              ? _selectedSeason!
              : seasonNumbers.first);
    final activeEpisodes = activeSeason == null
        ? const <CatalogEpisode>[]
        : groupedSeasons[activeSeason]!;
    final showMetadataStatus =
        item.metadataStatus.isNotEmpty && item.metadataStatus != 'ready';
    final useLazyEpisodes = activeEpisodes.length > _lazyEpisodeThreshold;

    return LayoutBuilder(
      builder: (context, constraints) {
        final sideInset = LumaPageMetrics.sideInset(
          constraints.maxWidth,
          maxWidth: _detailContentMaxWidth,
        );
        return CustomScrollView(
          controller: _scroll,
          cacheExtent: LumaLayout.scrollCacheExtent,
          slivers: [
            SliverToBoxAdapter(
              child: CatalogDetailHero(
                item: item,
                heroTag: widget.heroTag,
                loadBackdrop: widget.loadDetailArtwork,
                favorite: widget.favorite,
                savingFavorite: widget.savingFavorite,
                onPlay: widget.onPlay,
                onPlayFromStart: widget.onPlayFromStart,
                onToggleFavorite: widget.onToggleFavorite,
                television: false,
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  sideInset,
                  0,
                  sideInset,
                  activeEpisodes.isNotEmpty
                      ? 0
                      : LumaLayout.pagePaddingBottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (item.overview.isNotEmpty || metadataNotes.isNotEmpty) ...[
                      if (item.overview.isNotEmpty) ...[
                        const LumaSection(title: '简介'),
                        const SizedBox(height: LumaSpacing.sm),
                        CatalogExpandableOverview(overview: item.overview),
                      ],
                      if (metadataNotes.isNotEmpty) ...[
                        SizedBox(
                          height: item.overview.isNotEmpty
                              ? LumaSpacing.sm
                              : LumaSpacing.xs,
                        ),
                        Text(
                          metadataNotes.join(' · '),
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: surfaces.muted),
                        ),
                      ],
                      const SizedBox(height: LumaSpacing.xl),
                    ],
                    if (item.credits.isNotEmpty) ...[
                      const LumaSection(title: '演职员'),
                      const SizedBox(height: LumaSpacing.md),
                      CatalogCreditStrip(
                        credits: item.credits,
                        television: false,
                      ),
                      const SizedBox(height: LumaSpacing.xl),
                    ],
                    if (showVersions) ...[
                      LumaSection(
                        title: '版本',
                        trailing: Text(
                          '${item.versions.length} 个可播放版本',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: surfaces.muted),
                        ),
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      LumaGroup(
                        dividerIndent: 82,
                        children: [
                          for (final version in item.versions)
                            CatalogVersionTile(
                              key: ValueKey(version.mediaId),
                              version: version,
                              onPlay: () => widget.onPlay(version.mediaId),
                            ),
                        ],
                      ),
                      const SizedBox(height: LumaSpacing.xl),
                    ],
                    if (item.kind == CatalogKind.series) ...[
                      LumaSection(
                        title: '剧集',
                        trailing: Text(
                          '${item.episodeCount} 集',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: surfaces.muted),
                        ),
                      ),
                      if (seasonNumbers.length > 1) ...[
                        const SizedBox(height: LumaSpacing.sm),
                        _SeasonSwitcher(
                          seasons: seasonNumbers,
                          selectedSeason: activeSeason!,
                          onSelected: (season) =>
                              setState(() => _selectedSeason = season),
                        ),
                      ],
                      const SizedBox(height: LumaSpacing.md),
                    ],
                    if (item.kind != CatalogKind.series && showMetadataStatus)
                      Padding(
                        padding: const EdgeInsets.only(top: LumaSpacing.xs),
                        child: CatalogMetadataStatus(
                          status: item.metadataStatus,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (activeEpisodes.isNotEmpty && !useLazyEpisodes)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  sideInset,
                  0,
                  sideInset,
                  showMetadataStatus
                      ? LumaSpacing.md
                      : LumaLayout.pagePaddingBottom,
                ),
                sliver: SliverToBoxAdapter(
                  child: LumaGroup(
                    dividerIndent: 140,
                    children: [
                      for (final episode in activeEpisodes)
                        CatalogEpisodeTile(
                          key: ValueKey(episode.id),
                          episode: episode,
                          isCurrent: episode.mediaId == item.playableMediaId,
                          onTap: () => widget.onPlay(episode.mediaId),
                        ),
                    ],
                  ),
                ),
              )
            else if (activeEpisodes.isNotEmpty && useLazyEpisodes)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  sideInset,
                  0,
                  sideInset,
                  showMetadataStatus
                      ? LumaSpacing.md
                      : LumaLayout.pagePaddingBottom,
                ),
                sliver: DecoratedSliver(
                  decoration: BoxDecoration(
                    color: surfaces.surface,
                    borderRadius: BorderRadius.circular(LumaRadii.card),
                    boxShadow: elevation.card,
                  ),
                  sliver: SliverList.builder(
                    itemCount: activeEpisodes.length,
                    itemBuilder: (context, index) {
                      final episode = activeEpisodes[index];
                      final radius = _lazySlotRadius(
                        index,
                        activeEpisodes.length,
                      );
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CatalogEpisodeTile(
                            key: ValueKey(episode.id),
                            episode: episode,
                            isCurrent: episode.mediaId == item.playableMediaId,
                            borderRadius: radius,
                            onTap: () => widget.onPlay(episode.mediaId),
                          ),
                          if (index < activeEpisodes.length - 1)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 140,
                              ),
                              child: SizedBox(
                                height: LumaStroke.hairline,
                                width: double.infinity,
                                child: ColoredBox(color: surfaces.hairline),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            if (item.kind == CatalogKind.series && showMetadataStatus)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    sideInset,
                    LumaSpacing.xs,
                    sideInset,
                    LumaLayout.pagePaddingBottom,
                  ),
                  child: CatalogMetadataStatus(status: item.metadataStatus),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTelevisionContent(BuildContext context) {
    final episodeRows = _tvRows;
    _tvEpisodeRowExtent = CatalogEpisodeTile.televisionExtent(context);
    final style = Theme.of(context).textTheme.bodyMedium!;
    _tvSeasonRowExtent =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) *
            (style.height ?? 1.5) +
        LumaSpacing.lg +
        LumaSpacing.sm;
    final metadataNotes = _deduplicatedOriginAndRating(widget.item);
    final showVersions =
        widget.item.kind == CatalogKind.movie &&
        widget.item.versions.length > 1;

    final scrollBody = CustomScrollView(
      controller: _scroll,
      cacheExtent: LumaLayout.scrollCacheExtent,
      slivers: [
        SliverToBoxAdapter(
          child: CatalogDetailHero(
            item: widget.item,
            heroTag: widget.heroTag,
            loadBackdrop: widget.loadDetailArtwork,
            favorite: widget.favorite,
            savingFavorite: widget.savingFavorite,
            onPlay: widget.onPlay,
            onPlayFromStart: widget.onPlayFromStart,
            onToggleFavorite: widget.onToggleFavorite,
            television: true,
          ),
        ),
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: LumaTvLayout.contentMaxWidth,
              ),
              child: Padding(
                padding: LumaLayout.pagePadding(
                  top: 0,
                  bottom: widget.item.kind == CatalogKind.series
                      ? 0
                      : LumaLayout.pagePaddingBottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.item.overview.isNotEmpty) ...[
                      TvScrollableDetailRegion(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const CatalogSectionHeading(title: '简介'),
                            const SizedBox(height: LumaSpacing.sm),
                            Text(
                              widget.item.overview,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                    height: 1.6,
                                    letterSpacing: 0,
                                  ),
                            ),
                            if (metadataNotes.isNotEmpty) ...[
                              const SizedBox(height: LumaSpacing.md),
                              Text(
                                metadataNotes.join(' · '),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                            const SizedBox(height: LumaSpacing.xl),
                            if (widget.item.credits.isNotEmpty) ...[
                              const CatalogSectionHeading(title: '演职员'),
                              const SizedBox(height: LumaSpacing.md),
                              CatalogCreditStrip(
                                credits: widget.item.credits,
                                television: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: LumaSpacing.xl),
                    ] else if (widget.item.credits.isNotEmpty) ...[
                      TvScrollableDetailRegion(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const CatalogSectionHeading(title: '演职员'),
                            const SizedBox(height: LumaSpacing.md),
                            CatalogCreditStrip(
                              credits: widget.item.credits,
                              television: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: LumaSpacing.xl),
                    ],
                    if (showVersions) ...[
                      CatalogSectionHeading(
                        title: '版本',
                        trailing: '${widget.item.versions.length} 个可播放版本',
                      ),
                      const SizedBox(height: LumaSpacing.sm),
                      ...widget.item.versions.map(
                        (version) => CatalogVersionTile(
                          key: _versionKeys.putIfAbsent(
                            version.mediaId,
                            () => GlobalKey(),
                          ),
                          version: version,
                          onPlay: () => widget.onPlay(version.mediaId),
                          focusId: version.mediaId,
                          focusBorderWidth: LumaTvLayout.focusStroke,
                        ),
                      ),
                      const SizedBox(height: LumaSpacing.lg),
                    ],
                    if (widget.item.kind == CatalogKind.series) ...[
                      CatalogSectionHeading(
                        title: '剧集',
                        trailing: '${widget.item.episodeCount} 集',
                      ),
                      const SizedBox(height: LumaSpacing.md),
                    ],
                    if (widget.item.kind != CatalogKind.series &&
                        widget.item.metadataStatus.isNotEmpty &&
                        widget.item.metadataStatus != 'ready') ...[
                      const SizedBox(height: LumaSpacing.md),
                      CatalogMetadataStatus(status: widget.item.metadataStatus),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (episodeRows.isNotEmpty)
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final outside =
                  ((constraints.crossAxisExtent - LumaTvLayout.contentMaxWidth)
                      .clamp(0, double.infinity)) /
                  2;
              return SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  outside + LumaLayout.pagePaddingH,
                  0,
                  outside + LumaLayout.pagePaddingH,
                  widget.item.metadataStatus.isEmpty ||
                          widget.item.metadataStatus == 'ready'
                      ? LumaLayout.pagePaddingBottom
                      : 0,
                ),
                sliver: SliverList.builder(
                  itemCount: episodeRows.length,
                  itemBuilder: (context, index) => switch (episodeRows[index]) {
                    _SeasonHeadingRow(:final label) => SizedBox(
                      height: _tvSeasonRowExtent,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            top: LumaSpacing.lg,
                            bottom: LumaSpacing.sm,
                          ),
                          child: Text(
                            label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                    _EpisodeItemRow(:final episode) => SizedBox(
                      height: _tvEpisodeRowExtent,
                      child: CatalogEpisodeTile(
                        key: ValueKey(episode.id),
                        episode: episode,
                        isCurrent:
                            episode.mediaId == widget.item.playableMediaId,
                        onTap: () => widget.onPlay(episode.mediaId),
                        focusId: episode.id,
                        focusBorderWidth: LumaTvLayout.focusStroke,
                        onFocusChange: (focused) {
                          if (focused) {
                            final logical = _tvIds.indexOf(episode.id);
                            if (logical >= 0) {
                              _tvRevealSafe.track(logical);
                            }
                          }
                        },
                      ),
                    ),
                  },
                ),
              );
            },
          ),
        if (widget.item.kind == CatalogKind.series &&
            widget.item.metadataStatus.isNotEmpty &&
            widget.item.metadataStatus != 'ready')
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: LumaTvLayout.contentMaxWidth,
                ),
                child: Padding(
                  padding: LumaLayout.pagePadding(top: LumaSpacing.md),
                  child: CatalogMetadataStatus(
                    status: widget.item.metadataStatus,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    // TV 外层集合管理版本/选集的方向移动与离屏滚动交接；纵向单列。
    return TvFocusCollection(
      itemIds: _tvIds,
      axis: Axis.vertical,
      columns: 1,
      revealIndex: _revealIndex,
      child: scrollBody,
    );
  }

  List<_EpisodeListRow> _episodeRows(CatalogItem item) {
    final rows = <_EpisodeListRow>[];
    int? season;
    for (final episode in item.episodes) {
      if (season != episode.seasonNumber) {
        season = episode.seasonNumber;
        rows.add(_SeasonHeadingRow(_seasonLabel(season)));
      }
      rows.add(_EpisodeItemRow(episode));
    }
    return rows;
  }
}

/// 分季切换器：4 季及以内用凹槽分段控件，超过 4 季改用横滑胶囊条避免挤压。
class _SeasonSwitcher extends StatelessWidget {
  const _SeasonSwitcher({
    required this.seasons,
    required this.selectedSeason,
    required this.onSelected,
  });

  final List<int> seasons;
  final int selectedSeason;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    if (seasons.length <= 4) {
      return Align(
        alignment: Alignment.centerLeft,
        child: LumaSegmented<int>(
          key: const ValueKey('catalog-season-segmented'),
          value: selectedSeason,
          onChanged: onSelected,
          options: [
            for (final season in seasons)
              LumaSegmentOption<int>(
                value: season,
                label: _seasonLabel(season),
              ),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      key: const ValueKey('catalog-season-pills'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < seasons.length; i++) ...[
            if (i > 0) const SizedBox(width: LumaSpacing.xs),
            LumaPill(
              label: _seasonLabel(seasons[i]),
              selected: seasons[i] == selectedSeason,
              onTap: () => onSelected(seasons[i]),
            ),
          ],
        ],
      ),
    );
  }
}

/// 将剧集按季分组并按正片升序、特别篇（0）置后排列。
Map<int, List<CatalogEpisode>> _groupEpisodesBySeason(CatalogItem item) {
  if (item.episodes.isEmpty) return const {};
  final buckets = <int, List<CatalogEpisode>>{};
  for (final episode in item.episodes) {
    final season = episode.seasonNumber < 0 ? 0 : episode.seasonNumber;
    buckets.putIfAbsent(season, () => <CatalogEpisode>[]).add(episode);
  }
  final orderedKeys = buckets.keys.toList()
    ..sort((left, right) {
      if (left == 0 && right != 0) return 1;
      if (right == 0 && left != 0) return -1;
      return left.compareTo(right);
    });
  return {for (final key in orderedKeys) key: buckets[key]!};
}

/// 默认定位到当前可续看/下一集所在季；未匹配时回落到第一季。
int? _defaultSeasonFor(CatalogItem item) {
  final grouped = _groupEpisodesBySeason(item);
  if (grouped.isEmpty) return null;
  for (final episode in item.episodes) {
    if (episode.mediaId == item.playableMediaId) {
      return episode.seasonNumber < 0 ? 0 : episode.seasonNumber;
    }
  }
  for (final episode in item.episodes) {
    if (episode.progressMs > 0 && !episode.completed) {
      return episode.seasonNumber < 0 ? 0 : episode.seasonNumber;
    }
  }
  return grouped.keys.first;
}

/// 对制片地区与内容分级做不区分大小写的去重，避免重复文案。
List<String> _deduplicatedOriginAndRating(CatalogItem item) {
  final seen = <String>{};
  final result = <String>[];
  for (final country in item.countries) {
    final value = country.name.trim();
    if (value.isEmpty) continue;
    if (seen.add(value.toLowerCase())) {
      result.add(value);
    }
  }
  final certification = item.certification.trim();
  if (certification.isNotEmpty && seen.add(certification.toLowerCase())) {
    result.add(certification);
  }
  return result;
}

String _seasonLabel(int seasonNumber) =>
    seasonNumber == 0 ? '特别篇' : '第 $seasonNumber 季';

BorderRadius _lazySlotRadius(int index, int total) {
  if (total <= 1) return BorderRadius.circular(LumaRadii.card);
  if (index == 0) {
    return const BorderRadius.vertical(top: Radius.circular(LumaRadii.card));
  }
  if (index == total - 1) {
    return const BorderRadius.vertical(bottom: Radius.circular(LumaRadii.card));
  }
  return BorderRadius.zero;
}

sealed class _EpisodeListRow {
  const _EpisodeListRow();
}

final class _SeasonHeadingRow extends _EpisodeListRow {
  const _SeasonHeadingRow(this.label);

  final String label;
}

final class _EpisodeItemRow extends _EpisodeListRow {
  const _EpisodeItemRow(this.episode);

  final CatalogEpisode episode;
}
