// 服务器身份摘要与详情弹层：主界面仅展示软底图标井、名称、在线绿点、地址、重命名按钮与克制摘要行；
// 平台架构、数据库、服务端版本等技术参数收进「关于此服务器」弹层的 LumaKeyValueList。
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../data/models/server_profile.dart';
import '../../../shared/ui/luma_ui.dart';

/// 「服务器」分组首行的身份摘要内容，与下方「关于此服务器」行共处同一 [LumaGroup]。
class ServerSettingsCard extends StatelessWidget {
  /// 创建服务器身份摘要行。
  const ServerSettingsCard({
    super.key,
    required this.server,
    required this.mediaCount,
    required this.onEditAlias,
  });

  /// 当前已连接的服务器信息。
  final ServerProfile server;

  /// 当前已索引或已加载的媒体项目总数。
  final int mediaCount;

  /// 点击右上角编辑图标重命名本地别名时的回调。
  final VoidCallback onEditAlias;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LumaSpacing.md,
        LumaSpacing.md,
        LumaSpacing.sm,
        LumaSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const LumaIconWell(icon: Icons.dns_rounded),
          // 16 边距 + 38 图标井 + 14 间距 = 68dp，对齐 LumaGroup 默认缩进细线。
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        server.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: surfaces.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: LumaSpacing.xs),
                    Semantics(
                      label: '已连接',
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: context.luma.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  server.address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.muted,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${server.sourceCount} 个媒体源 · $mediaCount 项',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: LumaSpacing.xs),
          LumaIconButton(
            icon: Icons.edit_rounded,
            tooltip: '重命名',
            variant: LumaIconButtonVariant.surface,
            onPressed: onEditAlias,
          ),
        ],
      ),
    );
  }
}

/// 打开「关于此服务器」信息弹层，集中展示服务器技术参数与媒体库规模。
///
/// 窄屏以底部抽屉呈现，宽屏以居中圆角浮层呈现；取消或关闭无返回值。
Future<void> showServerInfoSheet(
  BuildContext context, {
  required ServerProfile server,
  required int mediaCount,
  required String networkLabel,
}) {
  final platformArch = [
    if (server.platform != null && server.platform!.isNotEmpty)
      server.platform!,
    if (server.architecture != null && server.architecture!.isNotEmpty)
      server.architecture!,
  ].join(' ').trim();

  final entries = <LumaKeyValueEntry>[
    LumaKeyValueEntry(label: '服务器名称', value: server.name),
    LumaKeyValueEntry(label: '服务器地址', value: server.address),
    if (platformArch.isNotEmpty)
      LumaKeyValueEntry(label: '平台架构', value: platformArch),
    if (server.database != null && server.database!.isNotEmpty)
      LumaKeyValueEntry(label: '数据库', value: 'Database: ${server.database}'),
    if (server.version != null && server.version!.isNotEmpty)
      LumaKeyValueEntry(label: '服务端版本', value: 'Version: ${server.version}'),
    LumaKeyValueEntry(label: '网络通道', value: networkLabel),
    LumaKeyValueEntry(label: '媒体源数', value: '${server.sourceCount} 个'),
    LumaKeyValueEntry(label: '媒体项目数', value: '$mediaCount 项'),
  ];

  return showLumaSheet<void>(
    context,
    title: '关于此服务器',
    builder: (_) => LumaKeyValueList(
      entries: entries,
      elevation: LumaElevationLevel.flat,
    ),
  );
}
