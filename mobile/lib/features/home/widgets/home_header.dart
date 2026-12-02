// 首页顶部问候栏：手机端展示符号标志与时段问候横向并排，宽屏省略标志避免与左侧栏重复；
// 副文案展示当前服务器名称，扫描进行中直接内联 14dp 琥珀进度环并支持点击跳转设置。
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_navigation.dart';
import '../../../app/app_scope.dart';
import '../../../core/theme.dart';
import '../../../shared/branding/brand_mark.dart';
import '../../../shared/interaction/luma_focusable_surface.dart';
import '../../../shared/ui/luma_ui.dart';
import '../../shell/app_destination.dart';
import '../../shell/widgets/adaptive_app_navigation.dart';

/// 首页顶部栏：承担时段问候、服务器/扫描内联状态、双击回顶与搜索入口。
///
/// 不持有媒体列表状态，仅监听会话与设置控制器以响应服务器名称和扫描状态变化。
class HomeTopBar extends StatelessWidget {
  /// 创建首页顶部栏；测试可通过 [now] 固定问候时段，通过 [onOpenSettings] 接管扫描点击。
  const HomeTopBar({
    super.key,
    required this.onOpenSearch,
    required this.onScrollToTop,
    this.onOpenSettings,
    this.now,
  });

  /// 打开搜索页面，不创建或修改搜索条件。
  final VoidCallback onOpenSearch;

  /// 双击左侧品牌或问候区时回到首页顶部。
  final VoidCallback onScrollToTop;

  /// 点击内联扫描进度时的回调；为空时默认跳转设置页。
  final VoidCallback? onOpenSettings;

  /// 可选时钟覆盖，用于单测固定问候语；生产环境为空并读取系统当前时间。
  final DateTime? now;

  /// 按小时返回简洁中文时段问候语。
  static String greetingForHour(int hour) {
    if (hour >= 5 && hour < 11) return '早上好';
    if (hour >= 11 && hour < 14) return '中午好';
    if (hour >= 14 && hour < 18) return '下午好';
    return '晚上好';
  }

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
    final dependencies = AppScope.maybeOf(context);
    final listenables = <Listenable>[
      if (dependencies != null) dependencies.session,
      if (dependencies != null) dependencies.settings,
    ];
    final listenable = Listenable.merge(listenables);

    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final serverName = dependencies?.session.server?.name.trim() ?? '';
        final settings = dependencies?.settings;
        final isScanning = settings?.isScanning ?? false;
        final scanProgress = settings?.scanProgress;
        final scanLabel = settings?.scanStatusLabel ?? '';

        return LayoutBuilder(
          builder: (context, constraints) {
            final inset = LumaPageMetrics.sideInset(constraints.maxWidth);
            final wide =
                constraints.maxWidth >= LumaLayout.navigationRailBreakpoint ||
                (context.findAncestorWidgetOfExactType<
                          AdaptiveAppNavigation
                        >() !=
                        null &&
                    MediaQuery.sizeOf(context).width >=
                        LumaLayout.navigationRailBreakpoint);
            return Padding(
              padding: EdgeInsets.fromLTRB(
                inset,
                LumaLayout.pagePaddingTop,
                inset,
                LumaSpacing.sm,
              ),
              child: _buildRow(
                context,
                wide: wide,
                serverName: serverName,
                isScanning: isScanning,
                scanProgress: scanProgress,
                scanLabel: scanLabel,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRow(
    BuildContext context, {
    required bool wide,
    required String serverName,
    required bool isScanning,
    required double? scanProgress,
    required String scanLabel,
  }) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final greeting = greetingForHour((now ?? DateTime.now()).hour);
    final greetingStyle =
        (wide ? theme.textTheme.headlineMedium : theme.textTheme.headlineSmall)
            ?.copyWith(color: surfaces.ink);
    final hasSubtitle = serverName.isNotEmpty || isScanning;

    final greetingHeader = Semantics(
      label: '回到顶部',
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTap: onScrollToTop,
        child: SizedBox(
          width: double.infinity,
          child: Text(greeting, style: greetingStyle),
        ),
      ),
    );

    final titleColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        greetingHeader,
        if (hasSubtitle) ...[
          const SizedBox(height: LumaSpacing.xxs),
          _HeaderSubtitle(
            serverName: serverName,
            isScanning: isScanning,
            scanProgress: scanProgress,
            scanLabel: scanLabel,
            onOpenSettings: () => _openSettings(context),
          ),
        ],
      ],
    );

    final leadingContent = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (!wide) ...[
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onDoubleTap: onScrollToTop,
            child: const BrandMark(
              variant: BrandMarkVariant.symbol,
              height: 34,
            ),
          ),
          const SizedBox(width: LumaSpacing.sm),
        ],
        Expanded(child: titleColumn),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: LumaLayout.minTapTarget,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: leadingContent,
            ),
          ),
        ),
        const SizedBox(width: LumaSpacing.xs),
        LumaIconButton(
          icon: Icons.search_rounded,
          tooltip: '搜索',
          variant: LumaIconButtonVariant.surface,
          onPressed: onOpenSearch,
        ),
      ],
    );
  }
}

/// 头部副文案行：常规展示服务器名，扫描中内联 14dp 琥珀微进度环与状态文案并可点入设置。
class _HeaderSubtitle extends StatelessWidget {
  const _HeaderSubtitle({
    required this.serverName,
    required this.isScanning,
    required this.scanProgress,
    required this.scanLabel,
    required this.onOpenSettings,
  });

  final String serverName;
  final bool isScanning;
  final double? scanProgress;
  final String scanLabel;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.lumaSurfaces;
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: surfaces.muted,
    );

    if (!isScanning) {
      return Text(
        serverName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: mutedStyle,
      );
    }

    final scanIndicator = LumaFocusableSurface(
      label: '查看扫描状态：$scanLabel',
      onActivate: onOpenSettings,
      borderRadius: BorderRadius.circular(LumaRadii.small),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              value: (scanProgress ?? 0) > 0 ? scanProgress : null,
              color: surfaces.accent,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              scanLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: surfaces.accentText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );

    if (serverName.isEmpty) return scanIndicator;

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: LumaSpacing.xxs,
      runSpacing: 2,
      children: [
        Text('$serverName ·', style: mutedStyle),
        scanIndicator,
      ],
    );
  }
}
