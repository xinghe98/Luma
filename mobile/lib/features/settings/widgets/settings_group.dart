// 设置分组容器：基于 LumaGroup 的轻量兼容包装，统一为多行设置项提供圆角表面与缩进细线。
// 自身无状态，分组顺序与标题文案由调用方页面决定。
import 'package:flutter/material.dart';

import '../../../shared/ui/luma_ui.dart';

/// 一组设置项的标题加分组表面容器，内部委托 [LumaGroup] 渲染行间细线与槽位圆角。
class SettingsGroup extends StatelessWidget {
  /// 创建设置分组容器。
  const SettingsGroup({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.dividerIndent = 68,
  });

  /// 分组上方柔和标题。
  final String title;

  /// 组内设置行组件列表。
  final List<Widget> children;

  /// 可选分组下方辅助说明。
  final String? footer;

  /// 行间缩进细线起点，默认对齐标准图标井右侧。
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return LumaGroup(
      title: title,
      footer: footer,
      dividerIndent: dividerIndent,
      children: children,
    );
  }
}
