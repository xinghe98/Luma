// 主题模式选择控件：图标随当前模式变化，点开 LumaMenuButton 在三种主题间切换。
// 不持有业务状态，选中值与变更回调由外部控制器提供；兼容独立挂载场景。
import 'package:flutter/material.dart';

import '../../../shared/ui/luma_ui.dart';

/// 主题模式菜单按钮；图标随 [value] 变化，通过 [LumaMenuButton] 展示三态勾选菜单。
class ThemeModeButton extends StatelessWidget {
  /// 创建主题模式切换按钮。
  const ThemeModeButton({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// 当前生效的主题模式。
  final ThemeMode value;

  /// 用户选中某个模式时触发，持久化与去重由上层控制器处理。
  final ValueChanged<ThemeMode> onChanged;

  static const _options = [
    (ThemeMode.system, '跟随系统', Icons.brightness_auto_rounded),
    (ThemeMode.light, '浅色', Icons.light_mode_outlined),
    (ThemeMode.dark, '深色', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final current = _options.firstWhere((option) => option.$1 == value);
    return LumaMenuButton<ThemeMode>(
      tooltip: '主题：${current.$2}',
      sheetTitle: '外观主题',
      onSelected: onChanged,
      items: [
        for (final (mode, label, icon) in _options)
          LumaMenuItem<ThemeMode>(
            value: mode,
            label: label,
            icon: icon,
            selected: mode == value,
          ),
      ],
      builder: (context, openMenu) => LumaIconButton(
        icon: current.$3,
        tooltip: '主题：${current.$2}',
        variant: LumaIconButtonVariant.surface,
        onPressed: openMenu,
      ),
    );
  }
}
