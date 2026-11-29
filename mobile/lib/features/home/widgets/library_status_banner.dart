// 首页扫描异常横幅：常规扫描中已内联到首页头部副文案，本组件仅在扫描出错或中断时
// 展示警示条，并按局部约束对齐 LumaPageMetrics 版心，不再依赖 MediaQuery。
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_navigation.dart';
import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../shell/app_destination.dart';

/// 显示扫描异常的柔和横幅；无异常时返回空占位，不占布局空间。
class LibraryStatusBanner extends StatelessWidget {
  /// 创建扫描异常横幅；测试可通过 [onOpenSettings] 接管跳转。
  const LibraryStatusBanner({super.key, this.onOpenSettings});

  /// 点击「查看」动作时的回调；为空时默认跳转设置页。
  final VoidCallback? onOpenSettings;

  void _openSettings(BuildContext context) {
    final override = onOpenSettings;
    if (override != null) {
      override();
      return;
    }
    if (GoRouter.maybeOf(context) != null) {
      context.goToDestination(AppDestination.settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        if (!settings.hasScanProblem) {
          return const SizedBox.shrink();
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final inset = LumaPageMetrics.sideInset(constraints.maxWidth);
            return Padding(
              padding: EdgeInsets.fromLTRB(inset, LumaSpacing.xs, inset, 0),
              child: LumaBanner(
                tone: LumaBannerTone.warning,
                icon: Icons.error_outline_rounded,
                title: settings.scanStatusLabel,
                message: settings.scanStatusDetails,
                actionLabel: '查看',
                onAction: () => _openSettings(context),
              ),
            );
          },
        );
      },
    );
  }
}
