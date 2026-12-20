// 作品详情影院首屏负责背景、海报、语义元信息与智能主播放操作。
// 普通端收藏按钮已上移至页面顶栏，首屏仅保留单一主播放按钮及有进度时的从头播放；
// TV 端委托 TvCatalogDetailHero 保持十英尺影院横幅与遥控首焦点行为。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import '../../../shared/media/authenticated_media_image.dart';
import '../../../shared/ui/luma_ui.dart';
import 'catalog_card.dart';
import 'tv_catalog_detail_hero.dart';

// 断点与海报尺寸集中在此，避免在布局分支里散落魔法数。
const _detailHeroMaxWidth = 1200.0;
const _wideBackdropHeight = 420.0;
const _posterWide = 240.0;
const _posterCompact = 128.0;
const _posterTiny = 104.0;
const _identityStackBreakpoint = 260.0;
const _posterShrinkBreakpoint = 360.0;

/// 以自然高度布局横幅、海报、语义元信息与播放主操作，适配窄屏、大字体与桌面宽屏。
class CatalogDetailHero extends StatelessWidget {
  /// 构建作品详情首屏；[heroTag] 仅连接来源海报，不叠加页面位移动画。
  const CatalogDetailHero({
    super.key,
    required this.item,
    this.heroTag,
    required this.loadBackdrop,
    required this.favorite,
    required this.savingFavorite,
    required this.onPlay,
    required this.onPlayFromStart,
    required this.onToggleFavorite,
    this.television = false,
  });

  final CatalogItem item;
  final String? heroTag;

  /// 路由过渡结束后才加载大背景图，等待期间保持稳定底色。
  final bool loadBackdrop;

  final bool favorite;
  final bool savingFavorite;
  final ValueChanged<String> onPlay;
  final ValueChanged<String> onPlayFromStart;
  final VoidCallback onToggleFavorite;

  /// TV：委托十英尺横幅，在首次有效内容出现时把焦点交给播放或收藏按钮。
  final bool television;

  @override
  Widget build(BuildContext context) {
    final startId = _startMediaId(item);
    if (television) {
      return TvCatalogDetailHero(
        item: item,
        heroTag: heroTag,
        loadBackdrop: loadBackdrop,
        favorite: favorite,
        savingFavorite: savingFavorite,
        onPlay: onPlay,
        onPlayFromStart: onPlayFromStart,
        onToggleFavorite: onToggleFavorite,
        startMediaId: startId,
      );
    }

    final surfaces = context.lumaSurfaces;
    final cue = _resolvePlaybackCue(item, startMediaId: startId);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isWide = width >= LumaLayout.navigationRailBreakpoint;
        final stackIdentity = width < _identityStackBreakpoint;
        final posterWidth = isWide
            ? _posterWide
            : width < _posterShrinkBreakpoint
            ? _posterTiny
            : _posterCompact;
        final horizontalPadding = LumaPageMetrics.horizontalPadding(width);
        final backdropFallback = ColoredBox(color: surfaces.sunken);
        final posterContent = _HeroPoster(item: item);
        final poster = SizedBox(
          width: posterWidth,
          child: heroTag == null
              ? posterContent
              : Hero(
                  tag: heroTag!,
                  createRectTween: CatalogCard.straightRectTween,
                  flightShuttleBuilder: CatalogCard.preserveSourceHeroFlight,
                  child: posterContent,
                ),
        );
        final backdrop = loadBackdrop
            ? AuthenticatedMediaImage(
                path: item.backdropUrl.isEmpty
                    ? item.thumbnailUrl
                    : item.backdropUrl,
                cacheWidth: isWide ? 1280 : 960,
                fadeInDuration: LumaMotion.forContext(
                  context,
                  LumaMotion.normal,
                ),
                fallback: backdropFallback,
              )
            : backdropFallback;
        final fadeOverlay = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LumaGradients.heroFade(surfaces.canvas),
          ),
        );

        if (isWide) {
          return _buildWideHero(
            context,
            backdrop: backdrop,
            fadeOverlay: fadeOverlay,
            poster: poster,
            cue: cue,
            horizontalPadding: horizontalPadding,
          );
        }
        return _buildPhoneHero(
          context,
          backdrop: backdrop,
          fadeOverlay: fadeOverlay,
          poster: poster,
          cue: cue,
          stackIdentity: stackIdentity,
          horizontalPadding: horizontalPadding,
        );
      },
    );
  }

  Widget _buildPhoneHero(
    BuildContext context, {
    required Widget backdrop,
    required Widget fadeOverlay,
    required Widget poster,
    required _PlaybackCue cue,
    required bool stackIdentity,
    required double horizontalPadding,
  }) {
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final minBackdropHeight = (viewportHeight * 0.52).clamp(320.0, 480.0);
    final canPlay = item.playableMediaId.isNotEmpty;

    return Stack(
      children: [
        Positioned.fill(child: backdrop),
        Positioned.fill(child: fadeOverlay),
        SafeArea(
          bottom: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minBackdropHeight),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                64 + LumaSpacing.md,
                horizontalPadding,
                LumaSpacing.lg,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stackIdentity) ...[
                    Align(alignment: Alignment.centerLeft, child: poster),
                    const SizedBox(height: LumaSpacing.md),
                    _HeroInformation(item: item, wide: false),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        poster,
                        const SizedBox(width: LumaSpacing.md),
                        Expanded(
                          child: _HeroInformation(item: item, wide: false),
                        ),
                      ],
                    ),
                  const SizedBox(height: LumaSpacing.lg),
                  LumaButton(
                    key: const ValueKey('catalog-detail-play'),
                    label: cue.primaryLabel,
                    icon: Icons.play_arrow_rounded,
                    size: LumaButtonSize.large,
                    playAccent: true,
                    expand: true,
                    onPressed: canPlay
                        ? () => onPlay(item.playableMediaId)
                        : null,
                  ),
                  if (cue.showReplay) ...[
                    const SizedBox(height: LumaSpacing.xs),
                    Align(
                      alignment: Alignment.center,
                      child: LumaButton(
                        key: const ValueKey('catalog-detail-replay'),
                        label: '从头播放',
                        icon: Icons.replay_rounded,
                        variant: LumaButtonVariant.ghost,
                        size: LumaButtonSize.small,
                        expand: false,
                        onPressed: () => onPlayFromStart(cue.startMediaId),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWideHero(
    BuildContext context, {
    required Widget backdrop,
    required Widget fadeOverlay,
    required Widget poster,
    required _PlaybackCue cue,
    required double horizontalPadding,
  }) {
    final canPlay = item.playableMediaId.isNotEmpty;

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _wideBackdropHeight,
          child: backdrop,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _wideBackdropHeight,
          child: fadeOverlay,
        ),
        SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _detailHeroMaxWidth),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  64 + LumaSpacing.xl,
                  horizontalPadding,
                  LumaSpacing.xl,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    poster,
                    const SizedBox(width: LumaSpacing.xl),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _HeroInformation(item: item, wide: true),
                          const SizedBox(height: LumaSpacing.lg),
                          Wrap(
                            spacing: LumaSpacing.sm,
                            runSpacing: LumaSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 144,
                                ),
                                child: LumaButton(
                                  key: const ValueKey('catalog-detail-play'),
                                  label: cue.primaryLabel,
                                  icon: Icons.play_arrow_rounded,
                                  size: LumaButtonSize.large,
                                  playAccent: true,
                                  onPressed: canPlay
                                      ? () => onPlay(item.playableMediaId)
                                      : null,
                                ),
                              ),
                              if (cue.showReplay)
                                LumaButton(
                                  key: const ValueKey('catalog-detail-replay'),
                                  label: '从头播放',
                                  icon: Icons.replay_rounded,
                                  variant: LumaButtonVariant.ghost,
                                  size: LumaButtonSize.medium,
                                  onPressed: () =>
                                      onPlayFromStart(cue.startMediaId),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroPoster extends StatelessWidget {
  const _HeroPoster({required this.item});

  final CatalogItem item;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    return ClipRRect(
      borderRadius: BorderRadius.circular(LumaRadii.poster),
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: AuthenticatedMediaImage(
          path: item.posterUrl,
          cacheWidth: 480,
          fallback: ColoredBox(
            color: surfaces.sunken,
            child: Icon(
              item.kind == CatalogKind.movie
                  ? Icons.movie_outlined
                  : Icons.tv_outlined,
              color: surfaces.muted,
              size: 52,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroInformation extends StatelessWidget {
  const _HeroInformation({required this.item, required this.wide});

  final CatalogItem item;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final resolution = formatSemanticResolution(item.resolution);
    final duration = item.kind == CatalogKind.movie
        ? _formatHumanDuration(item.durationMs)
        : '';
    final metaParts = <String>[
      if (item.year != null) '${item.year}',
      if (duration.isNotEmpty) duration,
      if (item.kind == CatalogKind.series && item.episodeCount > 0)
        '${item.episodeCount} 集',
      if (resolution.isNotEmpty) resolution,
    ];
    final hasRating = item.communityRating != null;
    final titleStyle = wide
        ? theme.textTheme.headlineLarge?.copyWith(color: surfaces.ink)
        : theme.textTheme.headlineMedium?.copyWith(color: surfaces.ink);
    final metaStyle = theme.textTheme.bodyMedium?.copyWith(
      color: surfaces.muted,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(item.title, style: titleStyle),
        if (item.originalTitle.isNotEmpty &&
            item.originalTitle != item.title) ...[
          const SizedBox(height: LumaSpacing.xxs),
          Text(
            item.originalTitle,
            style: theme.textTheme.bodyMedium?.copyWith(color: surfaces.muted),
          ),
        ],
        if (metaParts.isNotEmpty || hasRating) ...[
          const SizedBox(height: LumaSpacing.sm),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              if (metaParts.isNotEmpty)
                Text(metaParts.join(' · '), style: metaStyle),
              if (metaParts.isNotEmpty && hasRating) Text('·', style: metaStyle),
              if (hasRating)
                Text.rich(
                  TextSpan(
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: surfaces.accentText,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      TextSpan(
                        text: '★',
                        style: TextStyle(color: surfaces.accent),
                      ),
                      TextSpan(
                        text: ' ${item.communityRating!.toStringAsFixed(1)}',
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        if (item.genres.isNotEmpty) ...[
          const SizedBox(height: LumaSpacing.xs),
          Wrap(
            spacing: LumaSpacing.xs,
            runSpacing: 0,
            children: [
              for (final genre in item.genres.take(wide ? 4 : 3))
                LumaPill(label: genre.name),
            ],
          ),
        ],
      ],
    );
  }
}

class _PlaybackCue {
  const _PlaybackCue({
    required this.primaryLabel,
    required this.showReplay,
    required this.startMediaId,
  });

  final String primaryLabel;
  final bool showReplay;
  final String startMediaId;
}

/// 根据电影或当前剧集的观看进度推导主按钮文案，以及是否显示「从头播放」。
_PlaybackCue _resolvePlaybackCue(
  CatalogItem item, {
  required String startMediaId,
}) {
  CatalogEpisode? currentEpisode;
  if (item.kind == CatalogKind.series && item.episodes.isNotEmpty) {
    for (final episode in item.episodes) {
      if (episode.mediaId == item.playableMediaId) {
        currentEpisode = episode;
        break;
      }
    }
    currentEpisode ??= item.episodes.first;
  }

  final progressMs = currentEpisode != null && currentEpisode.progressMs > 0
      ? currentEpisode.progressMs
      : item.progressMs;
  final durationMs = currentEpisode?.durationMs ?? item.durationMs;
  final hasProgress = progressMs > 0;

  if (hasProgress) {
    final remainingMinutes = _remainingMinutes(
      durationMs: durationMs,
      progressMs: progressMs,
    );
    final label = remainingMinutes != null
        ? '继续观看 · 剩 $remainingMinutes 分钟'
        : '继续观看';
    return _PlaybackCue(
      primaryLabel: label,
      showReplay: startMediaId.isNotEmpty,
      startMediaId: startMediaId,
    );
  }

  final label =
      item.kind == CatalogKind.series &&
          currentEpisode != null &&
          currentEpisode.episodeNumber > 0
      ? '播放第 ${currentEpisode.episodeNumber} 集'
      : '播放';
  return _PlaybackCue(
    primaryLabel: label,
    showReplay: false,
    startMediaId: startMediaId,
  );
}

int? _remainingMinutes({required int? durationMs, required int progressMs}) {
  if (durationMs == null || durationMs <= progressMs) return null;
  final remaining = durationMs - progressMs;
  return (remaining / 60000).ceil().clamp(1, 9999);
}

/// 将电影毫秒时长格式化为自然的中文表达（如 2小时14分 / 45分钟）。
String _formatHumanDuration(int? durationMs) {
  if (durationMs == null || durationMs <= 0) return '';
  final totalMinutes = (durationMs / 60000).round();
  if (totalMinutes <= 0) return '1分钟';
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '$minutes分钟';
  if (minutes == 0) return '$hours小时';
  return '$hours小时$minutes分';
}

/// 电视剧优先从正片第一季开始，只有没有正片时才回退到特别篇。
String _startMediaId(CatalogItem item) {
  if (item.kind != CatalogKind.series || item.episodes.isEmpty) {
    return item.playableMediaId;
  }
  final indexed = item.episodes
      .where((episode) => episode.mediaId.isNotEmpty)
      .toList();
  final episodes = indexed.any((episode) => episode.seasonNumber > 0)
      ? indexed.where((episode) => episode.seasonNumber > 0).toList()
      : indexed;
  episodes.sort((left, right) {
    final season = left.seasonNumber.compareTo(right.seasonNumber);
    return season == 0
        ? left.episodeNumber.compareTo(right.episodeNumber)
        : season;
  });
  return episodes.isEmpty ? item.playableMediaId : episodes.first.mediaId;
}
