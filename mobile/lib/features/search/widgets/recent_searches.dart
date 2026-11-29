// 最近搜索历史组件：普通端展示分区标题与换行的历史胶囊；TV 端按需通过浮起菜单展开，
// 避免历史记录占据十英尺页面的垂直焦点路径。与 LumaSection、LumaButton、LumaPill、LumaMenuButton 协作。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';

/// 展示最近提交过的搜索关键词，支持一键回填查询或清空全部记录。
class RecentSearches extends StatelessWidget {
  /// 创建最近搜索区域；[terms] 为空时自动收缩不占空间。
  const RecentSearches({
    super.key,
    required this.terms,
    required this.onSelect,
    required this.onClear,
    this.television = false,
  });

  final List<String> terms;
  final ValueChanged<String> onSelect;
  final VoidCallback onClear;

  /// TV 按需展开历史菜单，避免记录占据结果墙的垂直空间。
  final bool television;

  @override
  Widget build(BuildContext context) {
    if (terms.isEmpty) return const SizedBox.shrink();
    if (television) {
      return LumaMenuButton<int>(
        tooltip: '最近搜索',
        television: true,
        onSelected: (index) {
          if (index == terms.length) {
            onClear();
          } else {
            onSelect(terms[index]);
          }
        },
        items: [
          for (var index = 0; index < terms.length; index++)
            LumaMenuItem<int>(
              value: index,
              label: terms[index],
              icon: Icons.history_rounded,
            ),
          LumaMenuItem<int>(
            value: terms.length,
            label: '清除搜索记录',
            icon: Icons.delete_outline_rounded,
            destructive: true,
          ),
        ],
        builder: (context, openMenu) => Tooltip(
          message: '最近搜索',
          excludeFromSemantics: true,
          child: LumaPill(
            label: '最近搜索',
            icon: Icons.history_rounded,
            trailingIcon: Icons.arrow_drop_down_rounded,
            focusBorderWidth: LumaTvLayout.focusStroke,
            onTap: openMenu,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: LumaSpacing.lg),
        LumaSection(
          title: '最近搜索',
          trailing: LumaButton(
            label: '清空',
            variant: LumaButtonVariant.ghost,
            size: LumaButtonSize.small,
            onPressed: onClear,
          ),
        ),
        const SizedBox(height: LumaSpacing.xs),
        Wrap(
          spacing: LumaSpacing.xs,
          runSpacing: LumaSpacing.xxs,
          children: [
            for (final term in terms)
              LumaPill(
                label: term,
                icon: Icons.history_rounded,
                onTap: () => onSelect(term),
              ),
          ],
        ),
      ],
    );
  }
}
