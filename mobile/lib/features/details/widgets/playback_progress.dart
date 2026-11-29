// 详情页最近播放进度条：使用晨光琥珀强调色标示进行中进度，未观看或非视频时自动隐藏。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/media_item.dart';
import '../../../data/models/media_types.dart';

/// 展示视频观看百分比与紧凑线性进度条。
class PlaybackProgress extends StatelessWidget {
  const PlaybackProgress({super.key, required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    if (item.type != MediaType.video || item.progress <= 0) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return Padding(
      padding: const EdgeInsets.only(top: LumaSpacing.lg),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                '最近播放进度',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: surfaces.ink,
                ),
              ),
              const Spacer(),
              Text(
                '${(item.progress * 100).round()}%',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: surfaces.accentText,
                ),
              ),
            ],
          ),
          const SizedBox(height: LumaSpacing.xs),
          LinearProgressIndicator(
            value: item.progress,
            minHeight: 4,
            color: surfaces.accent,
            backgroundColor: surfaces.sunken,
            borderRadius: BorderRadius.circular(LumaRadii.badge),
          ),
        ],
      ),
    );
  }
}
