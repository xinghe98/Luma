// 作品详情的简介折叠块、演职员条、版本行、剧集行与元数据状态条集中在此文件。
// 组件只渲染传入的不可变资料，所有播放行为始终交还给详情页面的回调。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_catalog.dart';
import '../../../shared/formatters/duration_formatter.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import '../../../shared/interaction/luma_focusable_surface.dart';
import '../../../shared/media/authenticated_media_image.dart';
import '../../../shared/media/cover_progress_bar.dart';
import '../../../shared/media/media_card.dart';
import '../../../shared/ui/luma_ui.dart';

final _episodePrefixPattern = RegExp(
  r'^(第\s*\d+\s*集|E\s*\d+|EP\s*\d+)',
  caseSensitive: false,
);

/// 显示详情分区标题及可选的右侧摘要。
class CatalogSectionHeading extends StatelessWidget {
  const CatalogSectionHeading({super.key, required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(color: surfaces.ink),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: surfaces.muted),
          ),
      ],
    );
  }
}

/// 可折叠作品简介：默认最多 4 行，仅在当前宽度下确实发生溢出时展示「展开全部 / 收起」。
class CatalogExpandableOverview extends StatefulWidget {
  const CatalogExpandableOverview({super.key, required this.overview});

  final String overview;

  @override
  State<CatalogExpandableOverview> createState() =>
      _CatalogExpandableOverviewState();
}

class _CatalogExpandableOverviewState extends State<CatalogExpandableOverview> {
  static const _collapsedLines = 4;
  bool _expanded = false;

  @override
  void didUpdateWidget(CatalogExpandableOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.overview != widget.overview) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final style = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: surfaces.ink,
      height: 1.6,
      letterSpacing: 0,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScaler = MediaQuery.textScalerOf(context);
        final painter = TextPainter(
          text: TextSpan(text: widget.overview, style: style),
          textDirection: Directionality.of(context),
          textScaler: textScaler,
          maxLines: _collapsedLines,
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.overview,
              maxLines: _expanded ? null : _collapsedLines,
              overflow: _expanded
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: style,
            ),
            if (overflows) ...[
              const SizedBox(height: LumaSpacing.xxs),
              LumaButton(
                key: const ValueKey('catalog-overview-toggle'),
                label: _expanded ? '收起' : '展开全部',
                variant: LumaButtonVariant.ghost,
                size: LumaButtonSize.small,
                accentText: true,
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// 横向显示演员头像，图片容器先固定为正方形再裁成正圆。
class CatalogCreditStrip extends StatelessWidget {
  /// 普通端保留横向头像条，电视端展开完整演职员供上下键逐屏阅读。
  const CatalogCreditStrip({
    super.key,
    required this.credits,
    this.television = false,
  });

  final List<CatalogCredit> credits;
  final bool television;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    if (television) {
      return Wrap(
        spacing: LumaSpacing.lg,
        runSpacing: LumaSpacing.lg,
        children: [
          for (final credit in credits)
            SizedBox(
              width: 168,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipOval(
                    child: SizedBox.square(
                      dimension: 72,
                      child: AuthenticatedMediaImage(
                        path: credit.profileUrl,
                        cacheWidth: 144,
                        cacheHeight: 144,
                        fallback: ColoredBox(
                          color: surfaces.sunken,
                          child: Icon(
                            Icons.person_rounded,
                            color: surfaces.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: LumaSpacing.sm),
                  Text(
                    credit.name,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (credit.character.isNotEmpty)
                    Text(
                      credit.character,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
        ],
      );
    }
    final cast = credits
        .where((credit) => credit.role == 'actor')
        .take(12)
        .toList();
    final visibleCredits = cast.isEmpty ? credits.take(12).toList() : cast;
    return SizedBox(
      height: 118,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: visibleCredits.length,
        separatorBuilder: (_, _) => const SizedBox(width: LumaSpacing.md),
        itemBuilder: (context, index) =>
            _CreditPortrait(credit: visibleCredits[index]),
      ),
    );
  }
}

class _CreditPortrait extends StatelessWidget {
  const _CreditPortrait({required this.credit});

  final CatalogCredit credit;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    return SizedBox(
      width: 64,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipOval(
            child: SizedBox.square(
              dimension: 56,
              child: AuthenticatedMediaImage(
                path: credit.profileUrl,
                cacheWidth: 112,
                cacheHeight: 112,
                fit: BoxFit.cover,
                fallback: ColoredBox(
                  color: surfaces.sunken,
                  child: Icon(Icons.person_rounded, color: surfaces.muted),
                ),
              ),
            ),
          ),
          const SizedBox(height: LumaSpacing.xs),
          Text(
            credit.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: surfaces.ink),
          ),
          if (credit.character.isNotEmpty)
            Text(
              credit.character,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: surfaces.muted),
            ),
        ],
      ),
    );
  }
}

/// 显示一个可播放的本地电影版本及其语义清晰度与编码资料。
class CatalogVersionTile extends StatelessWidget {
  const CatalogVersionTile({
    super.key,
    required this.version,
    required this.onPlay,
    this.focusId,
    this.autofocus = false,
    this.onFocusChange,
    this.focusBorderWidth = 2,
  });

  final CatalogVersion version;
  final VoidCallback onPlay;

  /// TV 集合内的稳定身份；非空时使用 LumaFocusableSurface 承载焦点描边。
  final String? focusId;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;
  final double focusBorderWidth;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final title = version.label.isEmpty ? '本地版本' : version.label;
    final metadata = [
      if (version.videoCodec.isNotEmpty) version.videoCodec.toUpperCase(),
      if (version.audioCodec.isNotEmpty) version.audioCodec.toUpperCase(),
      if (version.audioTrackCount > 1) '${version.audioTrackCount} 音轨',
    ].join(' · ');
    final sizeText = version.fileSize > 0
        ? _formatFileSize(version.fileSize)
        : null;
    final badge = _VersionBadge(
      label: version.label,
      resolution: version.resolution,
    );

    if (focusId == null) {
      return LumaTile(
        leading: badge,
        title: title,
        subtitle: metadata.isEmpty ? null : metadata,
        trailingValue: sizeText,
        trailing: Icon(
          Icons.play_arrow_rounded,
          size: LumaIconSize.compact,
          color: surfaces.muted,
        ),
        onTap: onPlay,
      );
    }

    // TV 路径：保持 LumaFocusableSurface 向外层 TvFocusCollection 注册焦点与回调。
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: LumaSpacing.sm,
        vertical: LumaSpacing.sm,
      ),
      child: Row(
        children: [
          badge,
          const SizedBox(width: LumaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                if (metadata.isNotEmpty)
                  Text(
                    metadata,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: surfaces.muted),
                  ),
              ],
            ),
          ),
          if (sizeText != null)
            Text(
              sizeText,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: surfaces.muted),
            ),
          const SizedBox(width: LumaSpacing.sm),
          Icon(Icons.play_arrow_rounded, color: surfaces.muted),
        ],
      ),
    );

    return LumaFocusableSurface(
      label: '播放$title',
      onActivate: onPlay,
      borderRadius: BorderRadius.circular(LumaRadii.small),
      focusId: focusId,
      autofocus: autofocus,
      onFocusChange: onFocusChange,
      focusBorderWidth: focusBorderWidth,
      child: content,
    );
  }
}

class _VersionBadge extends StatelessWidget {
  const _VersionBadge({required this.label, required this.resolution});

  final String label;
  final String resolution;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final semantic = _semanticVersionResolution(resolution, label);
    return Container(
      width: 52,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: surfaces.sunken,
        borderRadius: BorderRadius.circular(LumaRadii.pill),
      ),
      child: Text(
        semantic,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: surfaces.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String _semanticVersionResolution(String resolution, String label) {
  final fromResolution = formatSemanticResolution(resolution);
  if (fromResolution.isNotEmpty) return fromResolution;
  final fromLabel = formatSemanticResolution(label);
  if (fromLabel.isNotEmpty) return fromLabel;
  final upper = '$resolution $label'.toUpperCase();
  if (upper.contains('576') || upper.contains('480')) return 'SD';
  return '版本';
}

/// 显示刮削任务的非正常状态，使用行内横幅提示而不替换可阅读的资料内容。
class CatalogMetadataStatus extends StatelessWidget {
  const CatalogMetadataStatus({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (tone, icon, title) = switch (status) {
      'pending' => (
        LumaBannerTone.info,
        Icons.schedule_rounded,
        '资料等待更新',
      ),
      'refreshing' => (LumaBannerTone.progress, null, '资料正在更新'),
      'needs_review' => (
        LumaBannerTone.warning,
        Icons.error_outline_rounded,
        '资料匹配需要确认',
      ),
      'failed' => (
        LumaBannerTone.error,
        Icons.error_outline_rounded,
        '资料暂时无法更新',
      ),
      _ => (LumaBannerTone.progress, null, '资料状态更新中'),
    };
    return LumaBanner(tone: tone, icon: icon, title: title);
  }
}

/// 显示一个可播放的剧集条目，点击或键盘激活时由上层打开对应媒体。
class CatalogEpisodeTile extends StatelessWidget {
  const CatalogEpisodeTile({
    super.key,
    required this.episode,
    required this.onTap,
    this.isCurrent = false,
    this.borderRadius,
    this.focusId,
    this.autofocus = false,
    this.onFocusChange,
    this.focusBorderWidth = 2,
  });

  final CatalogEpisode episode;
  final VoidCallback onTap;

  /// 是否为当前续播或下一待看剧集，用于普通端点亮晨光琥珀信号。
  final bool isCurrent;

  /// 普通端惰性列表首尾项圆角；位于 LumaGroup 内时自动贴合容器裁切。
  final BorderRadius? borderRadius;

  /// TV 集合内的稳定身份；非空时使用 LumaFocusableSurface 承载焦点描边。
  final String? focusId;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;
  final double focusBorderWidth;

  /// TV 行高与远程揭示共用，容纳系统缩放后的两行标题和元数据。
  static double televisionExtent(BuildContext context) {
    final textHeight = MediaCard.textDetailsHeight(context);
    const artworkHeight = 112 * 9 / 16;
    return (textHeight > artworkHeight ? textHeight : artworkHeight) +
        LumaSpacing.md;
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final theme = Theme.of(context);
    final formattedTitle = _formatEpisodeTitle(episode);
    final semanticRes = formatSemanticResolution(episode.resolution);
    final duration = episode.durationMs != null
        ? formatDuration(Duration(milliseconds: episode.durationMs!))
        : '';
    final isInProgress = episode.progressMs > 0 && !episode.completed;
    final progress =
        isInProgress && episode.durationMs != null && episode.durationMs! > 0
        ? (episode.progressMs / episode.durationMs!).clamp(0.0, 1.0)
        : 0.0;

    if (focusId != null) {
      // TV 路径：保持原有简洁两行文字结构与焦点揭示几何，避免破坏 1.5x 大字行高断言。
      final tvMeta = [
        if (duration.isNotEmpty) duration,
        if (semanticRes.isNotEmpty) semanticRes,
      ].join(' · ');
      final content = Row(
        children: [
          _EpisodeThumbnail(episode: episode, progress: progress),
          const SizedBox(width: LumaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formattedTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                if (tvMeta.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: LumaSpacing.xs),
                    child: Text(
                      tvMeta,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Icon(
            Icons.play_arrow_rounded,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      );
      return LumaFocusableSurface(
        label: formattedTitle,
        onActivate: onTap,
        borderRadius: BorderRadius.circular(LumaRadii.small),
        focusId: focusId,
        autofocus: autofocus,
        onFocusChange: onFocusChange,
        focusBorderWidth: focusBorderWidth,
        child: content,
      );
    }

    // 普通端路径：区分进行中（晨光琥珀圆点+底边进度条）与已看完（柔和降权+完成标记）。
    final highlightActive = isInProgress || (isCurrent && !episode.completed);
    final remainingMinutes =
        isInProgress &&
            episode.durationMs != null &&
            episode.durationMs! > episode.progressMs
        ? ((episode.durationMs! - episode.progressMs) / 60000).ceil().clamp(
            1,
            9999,
          )
        : null;
    final metaParts = <String>[
      if (duration.isNotEmpty) duration,
      if (semanticRes.isNotEmpty) semanticRes,
      if (remainingMinutes != null)
        '剩 $remainingMinutes 分钟'
      else if (episode.completed)
        '已看完',
    ];
    final titleColor = episode.completed ? surfaces.muted : surfaces.ink;

    return LumaFocusableSurface(
      label: formattedTitle,
      onActivate: onTap,
      borderRadius: borderRadius ?? BorderRadius.zero,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: LumaSpacing.md,
        vertical: LumaSpacing.sm,
      ),
      child: Row(
        children: [
          _EpisodeThumbnail(episode: episode, progress: progress),
          const SizedBox(width: LumaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (highlightActive) ...[
                      DecoratedBox(
                        key: ValueKey('episode-active-dot-${episode.id}'),
                        decoration: BoxDecoration(
                          color: surfaces.accent,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 6),
                      ),
                      const SizedBox(width: LumaSpacing.xs),
                    ],
                    Expanded(
                      child: Text(
                        formattedTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: titleColor,
                          fontWeight: highlightActive
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                if (metaParts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: LumaSpacing.xxs),
                    child: Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: episode.completed
                            ? surfaces.faint
                            : surfaces.muted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: LumaSpacing.xs),
          Icon(
            episode.completed
                ? Icons.check_circle_rounded
                : Icons.play_arrow_rounded,
            size: LumaIconSize.compact,
            color: episode.completed
                ? surfaces.muted
                : highlightActive
                ? surfaces.accentText
                : surfaces.faint,
          ),
        ],
      ),
    );
  }
}

class _EpisodeThumbnail extends StatelessWidget {
  const _EpisodeThumbnail({required this.episode, required this.progress});

  final CatalogEpisode episode;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    return SizedBox(
      width: 112,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LumaRadii.small),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AuthenticatedMediaImage(
                path: episode.thumbnailUrl,
                cacheWidth: 224,
                fallback: ColoredBox(
                  color: surfaces.sunken,
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    color: surfaces.muted,
                  ),
                ),
              ),
              if (progress > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: CoverProgressBar(progress: progress),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 避免重复「第 N 集」前缀：当剧集标题本身已含集号前缀时直接返回原标题。
String _formatEpisodeTitle(CatalogEpisode episode) {
  final raw = episode.title.trim();
  if (raw.isEmpty) return '第 ${episode.episodeNumber} 集';
  if (_episodePrefixPattern.hasMatch(raw)) return raw;
  return '第 ${episode.episodeNumber} 集 · $raw';
}

String _formatFileSize(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
}
