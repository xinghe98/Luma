// 跨端搜索输入框：基于 LumaTextField 胶囊形态，支持响应式清除按钮与 TV 闸门浏览聚焦描边。
// 与 LumaTextField、LumaIconButton 及 TvTextFieldGate 协作，不持有查询业务状态。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';

/// 跨端胶囊搜索输入框；TV 端由外层闸门控制编辑焦点，普通端可直接点按输入与清除。
class SearchInput extends StatelessWidget {
  /// 创建搜索输入框；[clearTooltip] 默认「清除」，页面可按语境覆写（如「清除搜索」）。
  const SearchInput({
    super.key,
    required this.textController,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    this.focusNode,
    this.autofocus = false,
    this.television = false,
    this.remoteLayout = false,
    this.hintText = '搜索标题、标签或格式',
    this.clearTooltip = '清除',
  });

  final TextEditingController textController;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final FocusNode? focusNode;
  final bool autofocus;

  /// TV 外层闸门持浏览焦点时为 true，以晨光琥珀描边提示可按确定进入编辑。
  final bool television;

  /// 使用遥控输入尺寸（64dp），清空操作交由 TV 页面工具栏统一承接。
  final bool remoteLayout;

  /// 空内容时的占位文案。
  final String hintText;

  /// 清除按钮的无障碍语义与悬停提示文案。
  final String clearTooltip;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final height = remoteLayout ? 64.0 : LumaLayout.inputHeight;
    final pillRadius = BorderRadius.circular(LumaRadii.pill);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: textController,
      builder: (context, value, _) {
        final showClear = !remoteLayout && value.text.isNotEmpty;
        final field = LumaTextField(
          controller: textController,
          focusNode: focusNode,
          autofocus: autofocus,
          pill: true,
          height: height,
          hintText: hintText,
          prefixIcon: Icons.search_rounded,
          textInputAction: TextInputAction.search,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          suffix: showClear
              ? LumaIconButton(
                  icon: Icons.close_rounded,
                  tooltip: clearTooltip,
                  variant: LumaIconButtonVariant.ghost,
                  size: 36,
                  iconSize: LumaIconSize.compact,
                  iconColor: surfaces.muted,
                  focusBorderWidth: television ? LumaTvLayout.focusStroke : 2,
                  onPressed: onClear,
                )
              : null,
        );

        return DecoratedBox(
          key: const ValueKey('search-input-frame'),
          position: DecorationPosition.foreground,
          decoration: television
              ? BoxDecoration(
                  borderRadius: pillRadius,
                  border: Border.all(
                    color: surfaces.accent,
                    width: LumaTvLayout.focusStroke,
                  ),
                )
              : const BoxDecoration(),
          child: field,
        );
      },
    );
  }
}
