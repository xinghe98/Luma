// 详情页统一元信息与文件属性区块：以单张 LumaKeyValueList 承接时长、清晰度、格式、
// 文件大小、添加时间与路径来源，替代旧版碎片化方格与重复文件列表。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/media_item.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/formatters/date_formatter.dart';
import '../../../shared/formatters/duration_formatter.dart';
import '../../../shared/formatters/resolution_formatter.dart';
import '../../../shared/ui/luma_ui.dart';

/// 详情信息区块：合并媒体规格与文件属性至一张 [LumaKeyValueList]。
class MediaMetadata extends StatelessWidget {
  const MediaMetadata({super.key, required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final semantic = formatSemanticResolution(item.resolution);
    final resolutionText = item.resolution.isEmpty
        ? ''
        : (semantic.isNotEmpty && semantic != item.resolution
              ? '$semantic · ${item.resolution}'
              : item.resolution);
    final sourceLabel = item.sourceName.isNotEmpty
        ? item.sourceName
        : item.sourceId;

    final entries = <LumaKeyValueEntry>[
      if (item.type == MediaType.video && item.duration > Duration.zero)
        LumaKeyValueEntry(
          icon: Icons.schedule_rounded,
          label: '时长',
          value: formatDuration(item.duration),
        ),
      if (resolutionText.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.high_quality_outlined,
          label: '分辨率',
          value: resolutionText,
        ),
      if (item.format.isNotEmpty)
        LumaKeyValueEntry(
          icon: item.type == MediaType.video
              ? Icons.movie_filter_outlined
              : Icons.image_outlined,
          label: '格式',
          value: item.format,
        ),
      if (item.fileSize.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.data_usage_rounded,
          label: '文件大小',
          value: item.fileSize,
        ),
      LumaKeyValueEntry(
        icon: Icons.calendar_today_outlined,
        label: '添加时间',
        value: formatMediaDate(item.addedAt),
      ),
      if (sourceLabel.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.storage_rounded,
          label: '媒体源',
          value: sourceLabel,
        ),
      if (item.filename.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.insert_drive_file_outlined,
          label: '文件名',
          value: item.filename,
        ),
      if (item.directory.isNotEmpty)
        LumaKeyValueEntry(
          icon: Icons.folder_outlined,
          label: '路径',
          value: item.directory,
        ),
    ];

    if (entries.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LumaSection(title: '信息'),
        const SizedBox(height: LumaSpacing.sm),
        LumaKeyValueList(entries: entries),
      ],
    );
  }
}
