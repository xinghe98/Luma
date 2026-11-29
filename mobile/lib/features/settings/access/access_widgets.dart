// 登录设备行组件：以 LumaTile 展示可撤销会话并支持撤销操作，不暴露任何会话密钥。
// 协同 MemberDetailPage 在 LumaGroup 内渲染；不持有网络请求状态。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/api_access.dart';
import '../../../shared/ui/luma_ui.dart';

/// 单个已登录设备行，展示设备名称、到期状态与撤销按钮。
class LoginSessionTile extends StatelessWidget {
  /// 创建登录设备行组件。
  const LoginSessionTile({
    super.key,
    required this.session,
    required this.revoking,
    required this.onRevoke,
  });

  /// 当前要展示的已登录设备会话。
  final LoginSession session;

  /// 是否正在提交撤销请求；为 true 时以紧凑进度环替代撤销按钮。
  final bool revoking;

  /// 点击撤销设备时的回调；为空时禁用撤销操作。
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.lumaSurfaces;
    final expiresAt = session.expiresAt;
    final status = expiresAt == null
        ? '长期有效'
        : !expiresAt.isAfter(DateTime.now())
        ? '已过期'
        : '至 ${formatAccessDate(context, expiresAt)}';
    return LumaTile(
      icon: Icons.devices_outlined,
      title: session.name,
      subtitle: status,
      trailing: revoking
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: surfaces.accent,
              ),
            )
          : LumaIconButton(
              icon: Icons.block_outlined,
              tooltip: '撤销设备',
              variant: LumaIconButtonVariant.ghost,
              iconColor: onRevoke == null
                  ? null
                  : Theme.of(context).colorScheme.error,
              onPressed: onRevoke,
            ),
    );
  }
}

/// 将设备会话到期时间格式化为本地可读中等日期文案。
String formatAccessDate(BuildContext context, DateTime value) =>
    MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
