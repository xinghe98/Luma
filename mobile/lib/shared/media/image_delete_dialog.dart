// 图片永久删除的共用确认入口，供照片多选、信息面板和预览工具栏调用。
// 委托 showLumaConfirmSheet 收集用户确认，不发请求；关闭后由调用方校验会话并执行删除。
import 'package:flutter/material.dart';

import '../ui/luma_ui.dart';

/// 确认永久删除指定数量的服务器原图；取消、返回、Escape 或点击遮罩均返回 false。
Future<bool> confirmImageDeletion(
  BuildContext context, {
  required int count,
}) async {
  if (count <= 0) return false;
  return showLumaConfirmSheet(
    context,
    title: count == 1 ? '删除这张图片？' : '删除 $count 张图片？',
    message: '将永久删除服务器上的原文件，所有用户都将无法再查看。此操作无法撤销。',
    confirmLabel: '永久删除',
    cancelLabel: '取消',
    destructive: true,
  );
}
