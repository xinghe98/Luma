// 通用错误状态支持完整页面与保留旧内容时的行内柔和横幅（LumaBanner）。
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../ui/luma_banner.dart';
import '../ui/luma_button.dart';
import 'empty_state.dart';

/// 展示可配置的错误说明并触发重试，不负责管理请求状态。
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.onRetry,
    this.title = '媒体库暂时不可用',
    this.message = '没有成功读取服务器内容，请稍后重试。',
    this.retryLabel = '重新加载',
    this.icon = Icons.cloud_off_outlined,
    this.compact = false,
  });

  final VoidCallback onRetry;
  final String title;
  final String message;
  final String retryLabel;
  final IconData icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LumaLayout.pagePaddingH,
          vertical: LumaSpacing.xs,
        ),
        child: LumaBanner(
          tone: LumaBannerTone.error,
          icon: icon,
          title: title,
          message: message,
          actionLabel: retryLabel,
          onAction: onRetry,
        ),
      );
    }
    return EmptyState(
      icon: icon,
      title: title,
      message: message,
      action: LumaButton(
        label: retryLabel,
        icon: Icons.refresh_rounded,
        onPressed: onRetry,
      ),
    );
  }
}
