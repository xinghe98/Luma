// 通用确认弹层入口：统一委托 showLumaConfirmSheet，在窄屏以底部抽屉呈现，
// 宽屏与 TV 以居中大圆角弹窗呈现；不持有业务状态，仅返回用户的布尔确认结果。
import 'package:flutter/material.dart';

import '../../../app/app_scope.dart';
import '../../../shared/ui/luma_ui.dart';

/// 显示确认操作弹层；取消、返回键、Escape 和点击遮罩均返回 false。
/// [destructive] 为 true 时确认按钮使用警示色，TV 默认焦点仍在「取消」。
Future<bool> showConfirmationDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) {
  final television =
      AppScope.maybeOf(context)?.deviceProfile.isTelevision ?? false;
  return showLumaConfirmSheet(
    context,
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    destructive: destructive,
    television: television,
  );
}
