// TV 作品详情首屏横幅与身份资料区：承接十英尺影院横幅、播放/收藏/从头播放遥控焦点
// 与获焦滚动揭示；不持有网络或收藏持久化状态，所有动作均经由上层回调完成。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../shared/formatters/duration_formatter.dart';
import '../../../shared/media/authenticated_media_image.dart';
import 'catalog_card.dart';

/// TV 作品详情首屏横幅与身份资料，在首次有效内容出现时把焦点交给播放或收藏按钮。
class TvCatalogDetailHero extends StatelessWidget {
  /// 构建 TV 作品详情首屏；[loadBackdrop] 在路由过渡完成后打开大背景图加载。
  const TvCatalogDetailHero({
    super.key,
    required this.item,
    required this.heroTag,
    required this.loadBackdrop,
    required this.favorite,
    required this.savingFavorite,
    required this.onPlay,
    required this.onPlayFromStart,
    required this.onToggleFavorite,
    required this.startMediaId,
  });

  final CatalogItem item;
  final String? heroTag;
  final bool loadBackdrop;
  final bool favorite;
  final bool savingFavorite;
  final ValueChanged<String> onPlay;
  final ValueChanged<String> onPlayFromStart;
  final VoidCallback onToggleFavorite;
  final String startMediaId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final poster = _TvHeroPoster(item: item);
    final canPlay = item.playableMediaId.isNotEmpty;
    final metadata = [
      if (item.year != null) '${item.year}',
      if (item.kind == CatalogKind.movie && item.durationMs != null)
        formatDuration(Duration(milliseconds: item.durationMs!)),
      if (item.kind == CatalogKind.series) '${item.episodeCount} 集',
      if (item.resolution.isNotEmpty) item.resolution,
      if (item.communityRating != null)
        '★ ${item.communityRating!.toStringAsFixed(1)}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          key: const ValueKey('tv-catalog-cinematic-header'),
          children: [
            Positioned.fill(
              child: loadBackdrop
                  ? AuthenticatedMediaImage(
                      path: item.backdropUrl.isEmpty
                          ? item.thumbnailUrl
                          : item.backdropUrl,
                      cacheWidth: 1280,
                      fit: BoxFit.cover,
                      fallback: ColoredBox(color: colors.surface),
                    )
                  : ColoredBox(color: colors.surface),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LumaGradients.sideFade(colors.surface),
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) => Padding(
                padding: const EdgeInsets.all(LumaSpacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: LumaTvLayout.heroMinHeight,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width:
                          constraints.maxWidth >= LumaTvLayout.detailSplitWidth
                          ? constraints.maxWidth * 0.65
                          : constraints.maxWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineLarge,
                          ),
                          const SizedBox(height: LumaSpacing.sm),
                          Text(
                            metadata.join(' · '),
                            style: theme.textTheme.bodyLarge,
                          ),
                          const SizedBox(height: LumaSpacing.xl),
                          Wrap(
                            spacing: LumaSpacing.md,
                            runSpacing: LumaSpacing.sm,
                            children: [
                              FilledButton.icon(
                                key: const ValueKey('tv-catalog-play'),
                                autofocus: canPlay,
                                onFocusChange: _revealTvAction,
                                onPressed: canPlay
                                    ? () => onPlay(item.playableMediaId)
                                    : null,
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(
                                  item.progressMs > 0 ? '继续观看' : '播放',
                                ),
                              ),
                              OutlinedButton.icon(
                                autofocus: !canPlay && !savingFavorite,
                                onFocusChange: _revealTvAction,
                                onPressed: savingFavorite
                                    ? null
                                    : onToggleFavorite,
                                icon: Icon(
                                  favorite
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                ),
                                label: Text(favorite ? '已收藏' : '加入喜欢'),
                              ),
                              if (startMediaId.isNotEmpty)
                                TextButton.icon(
                                  onFocusChange: _revealTvAction,
                                  onPressed: () =>
                                      onPlayFromStart(startMediaId),
                                  icon: const Icon(Icons.replay_rounded),
                                  label: const Text('从头播放'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        Padding(
          key: const ValueKey('tv-catalog-identity'),
          padding: const EdgeInsets.all(LumaSpacing.xl),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 120,
                child: heroTag == null
                    ? poster
                    : Hero(
                        tag: heroTag!,
                        createRectTween: CatalogCard.straightRectTween,
                        flightShuttleBuilder:
                            CatalogCard.preserveSourceHeroFlight,
                        child: poster,
                      ),
              ),
              const SizedBox(width: LumaSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.originalTitle.isNotEmpty &&
                        item.originalTitle != item.title)
                      Text(
                        item.originalTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    const SizedBox(height: LumaSpacing.sm),
                    Text(
                      [
                        ...item.genres.map((genre) => genre.name),
                        ...item.countries.map((country) => country.name),
                        if (item.certification.isNotEmpty) item.certification,
                      ].join(' · '),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TvHeroPoster extends StatelessWidget {
  const _TvHeroPoster({required this.item});

  final CatalogItem item;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(LumaRadii.poster),
    child: AspectRatio(
      aspectRatio: 2 / 3,
      child: AuthenticatedMediaImage(
        path: item.posterUrl,
        cacheWidth: 480,
        fallback: Builder(
          builder: (context) {
            final scheme = Theme.of(context).colorScheme;
            return ColoredBox(
              color: scheme.surfaceContainerLow,
              child: Icon(
                item.kind == CatalogKind.movie
                    ? Icons.movie_outlined
                    : Icons.tv_outlined,
                color: scheme.onSurfaceVariant,
                size: 52,
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// 获焦后揭示实际按钮；刷新没有焦点变化时不会改变用户所在位置。
void _revealTvAction(bool focused) {
  if (!focused) return;
  final node = FocusManager.instance.primaryFocus;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = node?.context;
    if (context != null && context.mounted && node!.hasPrimaryFocus) {
      Scrollable.ensureVisible(context, alignment: 0.5);
    }
  });
}
