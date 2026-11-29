// 上传页辅助展示：已选数量/字节摘要与来源加载骨架。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/states/skeleton.dart';

/// “已选 N 张 · XX MB”一行摘要；使用等宽数字与次要文本色，小屏自然换行。
class UploadQueueSummary extends StatelessWidget {
  const UploadQueueSummary({
    super.key,
    required this.count,
    required this.bytes,
  });

  final int count;
  final int bytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return Text(
      '已选 $count 张 · ${formatUploadBytes(bytes)}',
      style: theme.textTheme.labelMedium?.copyWith(
        color: surfaces.muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// 上传队列与摘要共用的字节格式化；与缩略图格保持一致精度。
String formatUploadBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    final value = bytes / (1024 * 1024);
    return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '$bytes B';
}

/// 来源加载骨架：匹配目录卡、摘要与缩略图格层级，不替换既有队列内容。
class UploadSourcesSkeleton extends StatelessWidget {
  const UploadSourcesSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SkeletonBox(height: 68, radius: LumaRadii.card),
      SizedBox(height: LumaSpacing.lg),
      SkeletonBox(width: 140, height: 14),
      SizedBox(height: LumaSpacing.sm),
      Row(
        children: [
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: SkeletonBox(radius: LumaRadii.poster),
            ),
          ),
          SizedBox(width: LumaSpacing.sm),
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: SkeletonBox(radius: LumaRadii.poster),
            ),
          ),
          SizedBox(width: LumaSpacing.sm),
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: SkeletonBox(radius: LumaRadii.poster),
            ),
          ),
        ],
      ),
    ],
  );
}
