// 选图失败/剔除项的提示条：以 LumaBanner 警告态附着在队列上方，不阻断页面操作。
import 'package:flutter/material.dart';

import '../../../shared/ui/luma_ui.dart';

/// 图片选择器抛错或全部所选项被剔除时展示的可关闭警告提示。
class PickErrorBanner extends StatelessWidget {
  const PickErrorBanner({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return LumaBanner(
      tone: LumaBannerTone.warning,
      title: '选图提示',
      message: message,
      actionLabel: '关闭',
      onAction: onDismiss,
    );
  }
}
