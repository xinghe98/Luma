// 详情页右侧/下方信息主列：按标题摘要、主次动作、播放进度、统一信息卡与标签笔记顺序排布。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/formatters/date_formatter.dart';
import '../../../shared/formatters/duration_formatter.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import '../details_controller.dart';
import 'detail_actions.dart';
import 'detail_sections.dart';
import 'media_metadata.dart';
import 'playback_progress.dart';

/// 组合详情页的标题、语义摘要、操作区、播放进度、统一信息表与标签笔记。
class DetailInformation extends StatelessWidget {
  const DetailInformation({super.key, required this.controller});

  final DetailsController controller;

  @override
  Widget build(BuildContext context) {
    final item = controller.item;
    if (item == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final semanticResolution = formatSemanticResolution(item.resolution);
    final subtitleParts = <String>[
      if (item.type == MediaType.video && item.duration > Duration.zero)
        formatDuration(item.duration),
      if (semanticResolution.isNotEmpty) semanticResolution,
      if (item.fileSize.isNotEmpty) item.fileSize,
      formatMediaDate(item.addedAt),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          item.title,
          style: theme.textTheme.headlineLarge?.copyWith(color: surfaces.ink),
        ),
        if (subtitleParts.isNotEmpty) ...[
          const SizedBox(height: LumaSpacing.xs),
          Text(
            subtitleParts.join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: surfaces.muted),
          ),
        ],
        const SizedBox(height: LumaSpacing.lg),
        DetailActions(controller: controller),
        PlaybackProgress(item: item),
        const SizedBox(height: LumaSpacing.xl),
        MediaMetadata(item: item),
        const SizedBox(height: LumaSpacing.xl),
        DetailSections(controller: controller),
      ],
    );
  }
}
