// 媒体库排序菜单按钮：统一普通端与 TV 头部的排序入口，使用 LumaMenuButton 与 LumaPill 呈现。
// 组件不持有排序状态，选中值与变更回调均由调用方提供。
import 'package:flutter/material.dart';

import '../../../data/models/media_types.dart';
import '../../../shared/ui/luma_ui.dart';

/// 基于 [LumaMenuButton] 与 [LumaPill] 的排序选择按钮；选中新排序后通过 [onChanged] 回传。
class LibrarySortButton extends StatelessWidget {
  /// 构建排序按钮；[value] 为当前生效的排序，菜单项附带选中标记。
  /// [showDuration] 为 false 时（照片页）不提供「视频时长」排序；
  /// [compact] 为 true 时触发胶囊显示短文案（「最新」「标题」「时长」）。
  const LibrarySortButton({
    super.key,
    required this.value,
    required this.onChanged,
    this.showDuration = true,
    this.compact = false,
  });

  final MediaSort value;
  final ValueChanged<MediaSort> onChanged;
  final bool showDuration;
  final bool compact;

  /// 排序条件的完整展示文案，用于菜单与抽屉选项。
  static String labelOf(MediaSort sort) => switch (sort) {
    MediaSort.newest => '最新添加',
    MediaSort.title => '标题名称',
    MediaSort.duration => '视频时长',
  };

  /// 排序条件的紧凑展示文案，用于筛选栏胶囊触发器以适配窄屏。
  static String shortLabelOf(MediaSort sort) => switch (sort) {
    MediaSort.newest => '最新',
    MediaSort.title => '标题',
    MediaSort.duration => '时长',
  };

  @override
  Widget build(BuildContext context) {
    return LumaMenuButton<MediaSort>(
      tooltip: '排序方式',
      sheetTitle: '排序方式',
      items: [
        for (final sort in MediaSort.values)
          if (showDuration || sort != MediaSort.duration)
            LumaMenuItem<MediaSort>(
              value: sort,
              label: labelOf(sort),
              icon: Icons.swap_vert_rounded,
              selected: sort == value,
            ),
      ],
      onSelected: onChanged,
      builder: (context, openMenu) => LumaPill(
        label: compact ? shortLabelOf(value) : labelOf(value),
        icon: Icons.swap_vert_rounded,
        trailingIcon: Icons.keyboard_arrow_down_rounded,
        elevated: true,
        onTap: openMenu,
      ),
    );
  }
}
