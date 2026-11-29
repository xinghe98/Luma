// 首页「继续观看」主打卡片：16:9 沉浸封面叠加底部柔和遮罩、剩余时长、进度条与播放主钮。
// 宽屏时右侧承托最多 3 条「接着看」紧凑列表，窄屏仅渲染主卡并由首页货架接力展示其余项。
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/app_navigation.dart';
import '../../../core/theme.dart';
import '../../../data/models/media_item.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import '../../../shared/interaction/luma_focusable_surface.dart';
import '../../../shared/media/cover_progress_bar.dart';
import '../../../shared/media/media_artwork.dart';
import '../../../shared/ui/luma_ui.dart';

/// 首页「继续观看」主打卡片：左 7 沉浸封面与右下播放主钮，宽屏右 5 列出最多 3 条待播。
class ContinueSpotlight extends StatelessWidget {
  /// 创建继续观看主打区；[onPlay] 为空时点击播放主钮直接打开播放器。
  const ContinueSpotlight({
    super.key,
    required this.item,
    required this.upNext,
    required this.onOpen,
    this.onPlay,
  });

  /// 当前继续观看的首项。
  final MediaItem item;

  /// 宽屏侧栏展示的后续待播项，最多取前 3 条；手机端应传入空列表。
  final List<MediaItem> upNext;

  /// 点击卡片主体或「接着看」行时进入对应作品或条目的详情页。
  final ValueChanged<MediaItem> onOpen;

  /// 点击右下播放主钮的回调；为空时默认立即起播 [item]。
  final VoidCallback? onPlay;

  /// 按媒体剩余时长估算的分钟数，最小 1。
  static int remainingMinutes(MediaItem item) {
    final left = item.duration.inMilliseconds * (1 - item.progress);
    return (left / 60000).ceil().clamp(1, 1 << 31);
  }

  /// 拼装主打与待播行共享的剩余时长与语义清晰度副文案。
  static String formatMeta(MediaItem item) {
    final remaining = remainingMinutes(item);
    final resolution = formatSemanticResolution(item.resolution);
    return [
      '剩余 $remaining 分钟',
      if (resolution.isNotEmpty) resolution,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = LumaPageMetrics.sideInset(constraints.maxWidth);
        final padding = EdgeInsets.fromLTRB(
          inset,
          LumaSpacing.xs,
          inset,
          LumaSpacing.md,
        );
        final wide =
            constraints.maxWidth >= LumaLayout.navigationRailBreakpoint;
        if (wide && upNext.isNotEmpty) {
          return Padding(
            padding: padding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 7,
                  child: _SpotlightCard(
                    item: item,
                    wide: true,
                    onOpen: onOpen,
                    onPlay: onPlay,
                  ),
                ),
                const SizedBox(width: LumaSpacing.lg),
                Expanded(
                  flex: 5,
                  child: _UpNextCard(
                    items: upNext.take(3).toList(growable: false),
                    onOpen: onOpen,
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: padding,
          child: _SpotlightCard(
            item: item,
            wide: wide,
            onOpen: onOpen,
            onPlay: onPlay,
          ),
        );
      },
    );
  }
}

/// 16:9 沉浸主卡：卡片主体点击进入详情，右下独立 48dp 强调播放钮直达播放器。
class _SpotlightCard extends StatelessWidget {
  const _SpotlightCard({
    required this.item,
    required this.wide,
    required this.onOpen,
    this.onPlay,
  });

  final MediaItem item;
  final bool wide;
  final ValueChanged<MediaItem> onOpen;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = ContinueSpotlight.formatMeta(item);
    final radius = BorderRadius.circular(LumaRadii.card);
    final titleStyle =
        (wide ? theme.textTheme.headlineSmall : theme.textTheme.titleLarge)
            ?.copyWith(color: LumaColors.onPlayerInk);

    return Stack(
      children: [
        LumaFocusableSurface(
          label: '打开详情：${item.title}',
          onActivate: () => onOpen(item),
          borderRadius: radius,
          paintHoverFill: false,
          child: LumaCoverLift(
            borderRadius: radius,
            child: ClipRRect(
              borderRadius: radius,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaArtwork(
                      item: item,
                      useCardThumbnail: item.type == MediaType.video,
                      borderRadius: 0,
                    ),
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LumaGradients.bottomScrim(
                            LumaColors.playerInk,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: LumaSpacing.md,
                      right: LumaSpacing.md + 48 + LumaSpacing.sm,
                      bottom: LumaSpacing.md,
                      child: IgnorePointer(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: titleStyle,
                            ),
                            const SizedBox(height: LumaSpacing.xxs),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: LumaColors.onPlayerInkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: CoverProgressBar(
                        progress: item.progress,
                        height: 4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: LumaSpacing.md,
          bottom: LumaSpacing.md,
          child: LumaIconButton(
            variant: LumaIconButtonVariant.accent,
            playAccent: true,
            size: 48,
            icon: Icons.play_arrow_rounded,
            tooltip: '继续播放',
            onPressed:
                onPlay ??
                () => unawaited(context.openPlayer(item.id, initialItem: item)),
          ),
        ),
      ],
    );
  }
}

/// 宽屏右侧「接着看」表面卡：以轻盈 LumaSurface 承托最多 3 条紧凑待播行。
class _UpNextCard extends StatelessWidget {
  const _UpNextCard({required this.items, required this.onOpen});

  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return LumaSurface(
      radius: LumaRadii.card,
      padding: const EdgeInsets.all(LumaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '接着看',
            style: theme.textTheme.titleMedium?.copyWith(color: surfaces.ink),
          ),
          const SizedBox(height: LumaSpacing.sm),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: LumaSpacing.xs),
            _UpNextRow(item: items[i], onOpen: onOpen),
          ],
        ],
      ),
    );
  }
}

/// 宽屏侧栏单条待播：108 宽 16:9 缩略图 + 标题 + 剩余时长副文案。
class _UpNextRow extends StatelessWidget {
  const _UpNextRow({required this.item, required this.onOpen});

  final MediaItem item;
  final ValueChanged<MediaItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final meta = ContinueSpotlight.formatMeta(item);
    return LumaFocusableSurface(
      label: item.title,
      borderRadius: BorderRadius.circular(LumaRadii.medium),
      contentPadding: const EdgeInsets.all(LumaSpacing.xxs),
      onActivate: () => onOpen(item),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(LumaRadii.small),
            child: SizedBox(
              width: 108,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaArtwork(
                      item: item,
                      useCardThumbnail: item.type == MediaType.video,
                      borderRadius: 0,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: CoverProgressBar(
                        progress: item.progress,
                        height: 3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: LumaSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: surfaces.ink,
                  ),
                ),
                const SizedBox(height: LumaSpacing.xxs),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
