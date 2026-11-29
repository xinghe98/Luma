// 连接状态行内反馈横幅：把连接阶段映射为 LumaBanner，并维持无障碍实时播报。
// 不持有网络或表单状态，仅呈现 ConnectionPhase 对应的语义提示。
import 'package:flutter/material.dart';

import '../../../shared/ui/luma_ui.dart';
import '../connection_controller.dart';

/// 在连接表单下方展示成功、失败或进行中的行内状态横幅。
class ConnectionNotice extends StatelessWidget {
  /// 创建连接状态横幅。
  const ConnectionNotice({
    super.key,
    required this.phase,
    required this.message,
  });

  /// 当前连接阶段，决定横幅色调与图标语义。
  final ConnectionPhase phase;

  /// 要向用户播报的中文状态文案。
  final String message;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (phase) {
      ConnectionPhase.success => (
        LumaBannerTone.info,
        Icons.check_circle_outline_rounded,
      ),
      ConnectionPhase.failure => (
        LumaBannerTone.error,
        Icons.error_outline_rounded,
      ),
      ConnectionPhase.idle ||
      ConnectionPhase.loading => (LumaBannerTone.progress, null),
    };
    return Semantics(
      liveRegion: true,
      child: LumaBanner(title: message, tone: tone, icon: icon),
    );
  }
}
