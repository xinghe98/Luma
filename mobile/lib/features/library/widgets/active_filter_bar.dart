// 媒体库已生效筛选的横向展示条：状态与收藏条件以可移除 LumaPill 呈现。
// 仅负责展示与回传，筛选状态仍由 LibraryController 持有。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/media_types.dart';
import '../../../shared/ui/luma_ui.dart';
import '../library_controller.dart';

/// 当前筛选条件的可视化条；无附加筛选时不渲染内容。
class ActiveFilterBar extends StatelessWidget {
  /// 构建筛选条；[controller] 的 status 与 favoritesOnly 决定各胶囊是否出现。
  const ActiveFilterBar({super.key, required this.controller});

  final LibraryController controller;

  /// 观看状态筛选的展示文案；与筛选弹层中的选项一致。
  static String statusLabel(WatchStatus status) => switch (status) {
    WatchStatus.unwatched => '未观看',
    WatchStatus.watching => '观看中',
    WatchStatus.watched => '已观看',
  };

  @override
  Widget build(BuildContext context) {
    if (!controller.hasExtraFilters) return const SizedBox.shrink();
    final status = controller.status;
    return Wrap(
      spacing: LumaSpacing.xs,
      runSpacing: LumaSpacing.xxs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (status != null)
          LumaPill(
            label: '状态：${statusLabel(status)}',
            selected: true,
            accentSelected: true,
            onRemove: () => controller.applyFilters(
              LibraryFilters(
                status: null,
                favoritesOnly: controller.favoritesOnly,
              ),
            ),
          ),
        if (controller.favoritesOnly)
          LumaPill(
            label: '仅收藏',
            selected: true,
            accentSelected: true,
            onRemove: () => controller.applyFilters(
              LibraryFilters(status: controller.status, favoritesOnly: false),
            ),
          ),
        LumaButton(
          label: '清除筛选',
          variant: LumaButtonVariant.ghost,
          size: LumaButtonSize.small,
          onPressed: controller.clearFilters,
        ),
      ],
    );
  }
}
