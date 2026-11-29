// 首页最近视频网格分区：普通端以 LumaSection 与 16:9 响应式网格展示，
// 版心与全站 LumaPageMetrics 对齐；TV 端继续沿用横向货架浏览。
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../data/models/media_item.dart';
import '../../../shared/media/media_actions.dart';
import '../../../shared/media/responsive_media_grid.dart';
import '../../../shared/ui/luma_ui.dart';
import 'horizontal_media_section.dart';

/// 展示首页最近加入视频（或个人视频）分区；列表为空时不占空间。
class RecentMediaSection extends StatelessWidget {
  /// 创建最近视频网格分区；普通端默认标题为「最近加入」，并支持可选「全部」入口。
  const RecentMediaSection({
    super.key,
    required this.items,
    required this.onOpenMedia,
    required this.onFavorite,
    this.title = '最近加入',
    this.seeAllLabel = '全部',
    this.onSeeAll,
  });

  final List<MediaItem> items;
  final MediaOpenCallback onOpenMedia;
  final ValueChanged<MediaItem> onFavorite;
  final String title;
  final String seeAllLabel;
  final VoidCallback? onSeeAll;

  /// TV 最近添加按横向货架浏览，普通端使用 LumaSection 与响应式 16:9 网格。
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final isTelevision = AppScope.of(context).deviceProfile.isTelevision;
    if (isTelevision) {
      return HorizontalMediaSection(
        title: '最近添加',
        heroPrefix: 'recent',
        items: items,
        onOpenMedia: onOpenMedia,
        onFavorite: onFavorite,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = LumaPageMetrics.sideInset(constraints.maxWidth);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            inset,
            LumaSpacing.md,
            inset,
            LumaSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LumaSection(
                title: title,
                seeAllLabel: seeAllLabel,
                onSeeAll: onSeeAll,
              ),
              const SizedBox(height: LumaSpacing.sm),
              ResponsiveMediaGrid(
                items: items,
                heroTagPrefix: 'recent',
                onTap: onOpenMedia,
                onFavorite: onFavorite,
              ),
            ],
          ),
        );
      },
    );
  }
}
