// 设置页：普通端使用 720dp 限宽 LumaPage 与 LumaGroup 分组组织服务器、外观、桌面窗口、媒体库、网络、访问与断开动作；
// TV 端保持独立的 TvSettingsContent 分支，管理入口与桌面窗口偏好仅在各自支持的普通端宿主展示。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_metadata.g.dart';
import '../../app/app_router.dart';
import '../../app/app_scope.dart';
import '../../core/extensions.dart';
import '../../core/theme.dart';
import '../../data/proxy/vmess_proxy_controller.dart';
import '../../data/repositories/source_repository.dart';
import '../../data/storage/desktop_preference_store.dart';
import '../../data/update/lan_update_config.dart';
import '../../shared/states/skeleton.dart';
import '../../shared/ui/luma_ui.dart';
import '../update/widgets/update_dialog.dart';
import 'dialogs/about_luma_dialog.dart';
import 'dialogs/confirmation_dialog.dart';
import 'dialogs/server_alias_dialog.dart';
import 'widgets/server_settings_card.dart';
import 'widgets/tv_settings_content.dart';

/// 应用设置主页面，承接服务器信息、外观切换、媒体扫描、管理子页入口与会话断开。
class SettingsPage extends StatefulWidget {
  /// 创建设置页。
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    final duration = LumaMotion.forContext(context, LumaMotion.normal);
    if (duration == Duration.zero) {
      _scroll.jumpTo(0);
    } else {
      unawaited(
        _scroll.animateTo(0, duration: duration, curve: LumaMotion.standard),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dependencies = AppScope.of(context);
    final settings = dependencies.settings;
    return ListenableBuilder(
      listenable: Listenable.merge([
        settings,
        dependencies.media,
        dependencies.session,
        dependencies.update,
        if (dependencies.proxy != null) dependencies.proxy!,
      ]),
      builder: (context, _) {
        final server = dependencies.session.server;
        if (server == null) {
          return LumaPage(
            width: LumaPageWidth.compact,
            applyHorizontalPadding: false,
            topBar: LumaTopBar.large(title: '设置', onScrollToTop: _scrollToTop),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: LumaLayout.settingsMaxWidth,
                ),
                child: const SettingsListSkeleton(items: 4),
              ),
            ),
          );
        }
        // TV 裁剪管理功能：观看为主，媒体源/成员访问/扫描留在普通端。
        final isTelevision = dependencies.deviceProfile.isTelevision;
        if (isTelevision) {
          return Scaffold(
            body: TvSettingsContent(
              scrollController: _scroll,
              onEditAlias: () => _editAlias(context),
              onClearCache: () => _clearCache(context),
              onCheckUpdate: () => _checkForUpdate(context),
              onAbout: () => showAboutLumaDialog(context),
              onDisconnect: () => _disconnect(context),
            ),
          );
        }

        final theme = Theme.of(context);
        final surfaces = context.lumaSurfaces;
        final proxy = dependencies.proxy;
        final mediaCount = dependencies.media.catalogCount > 0
            ? dependencies.media.catalogCount
            : dependencies.media.items.length;
        final networkLabel = proxy?.isActive == true
            ? 'VMess · ${proxy!.profile?.displayName ?? '已启动'}'
            : '直连';
        final canManageAccess =
            server.userRole == 'admin' &&
            server.capabilities.contains('users.manage') &&
            dependencies.sources != null;
        final canScan = server.can('scans.manage');

        return LumaPage.slivers(
          width: LumaPageWidth.compact,
          scrollKey: const PageStorageKey('settings-scroll'),
          controller: _scroll,
          topBar: LumaTopBar.large(title: '设置', onScrollToTop: _scrollToTop),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: LumaSpacing.xs),
                  LumaGroup(
                    title: '服务器',
                    children: [
                      ServerSettingsCard(
                        server: server,
                        mediaCount: mediaCount,
                        onEditAlias: () => _editAlias(context),
                      ),
                      LumaTile(
                        icon: Icons.info_outline_rounded,
                        title: '关于此服务器',
                        subtitle: networkLabel,
                        showChevron: true,
                        onTap: () => showServerInfoSheet(
                          context,
                          server: server,
                          mediaCount: mediaCount,
                          networkLabel: networkLabel,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LumaSpacing.lg),
                  LumaGroup(
                    title: '外观',
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(LumaSpacing.sm),
                        child: LumaSegmented<ThemeMode>(
                          key: const ValueKey('settings-theme-segmented'),
                          expanded: true,
                          value: settings.themeMode,
                          onChanged: settings.setThemeMode,
                          options: const [
                            LumaSegmentOption(
                              value: ThemeMode.system,
                              label: '跟随系统',
                            ),
                            LumaSegmentOption(
                              value: ThemeMode.light,
                              label: '浅色',
                            ),
                            LumaSegmentOption(
                              value: ThemeMode.dark,
                              label: '深色',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (!isTelevision && settings.supportsDesktopShell) ...[
                    const SizedBox(height: LumaSpacing.lg),
                    LumaGroup(
                      title: '桌面窗口',
                      footer:
                          '最小化到托盘后，主窗口隐藏且正在播放的视频会保留在独立桌面小窗；可通过系统托盘菜单彻底退出。',
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(LumaSpacing.sm),
                          child: LumaSegmented<DesktopCloseBehavior>(
                            key: const ValueKey(
                              'settings-close-behavior-segmented',
                            ),
                            expanded: true,
                            value: settings.closeBehavior,
                            onChanged: settings.setCloseBehavior,
                            options: const [
                              LumaSegmentOption(
                                value: DesktopCloseBehavior.hideToTray,
                                label: '最小化到托盘',
                              ),
                              LumaSegmentOption(
                                value: DesktopCloseBehavior.exitApp,
                                label: '直接退出应用',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: LumaSpacing.lg),
                  LumaGroup(
                    title: '媒体库',
                    children: [
                      LumaTile(
                        icon: Icons.sync_rounded,
                        iconAccent: settings.isScanning,
                        title: settings.scanStatusLabel,
                        subtitle: settings.scanStatusDetails,
                        trailing: settings.isScanning
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: surfaces.accent,
                                    ),
                                  ),
                                  const SizedBox(width: LumaSpacing.xs),
                                  Text(
                                    '${((settings.scanProgress ?? 0) * 100).round()}%',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(color: surfaces.accentText),
                                  ),
                                ],
                              )
                            : LumaButton(
                                variant: LumaButtonVariant.secondary,
                                size: LumaButtonSize.small,
                                label:
                                    settings.scanError?.contains('中断') == true
                                    ? '重新扫描'
                                    : '手动扫描',
                                onPressed: canScan
                                    ? () => settings.startScan(
                                        onComplete: () async {
                                          dependencies.catalog.invalidateAll();
                                          await dependencies.media.refresh();
                                          if (!context.mounted) return;
                                          final message =
                                              settings.hasScanProblem
                                              ? settings.scanError ??
                                                    settings.scanStatusLabel
                                              : '扫描与影视资料匹配完成，发现 '
                                                    '${settings.scanDiscoveredCount} 个媒体文件';
                                          context.showLumaSnack(message);
                                        },
                                      )
                                    : null,
                              ),
                      ),
                      if (server.can('sources.manage') &&
                          dependencies.sources is MutableSourceRepository)
                        LumaTile(
                          icon: Icons.folder_copy_outlined,
                          title: '媒体源',
                          subtitle: '管理个人视频、照片、电影或电视剧目录',
                          showChevron: true,
                          onTap: () =>
                              context.pushNamed<void>(AppRoute.librarySources),
                        ),
                    ],
                  ),
                  if (proxy != null) ...[
                    const SizedBox(height: LumaSpacing.lg),
                    LumaGroup(
                      title: '网络',
                      children: [
                        LumaTile(
                          icon: Icons.hub_outlined,
                          iconAccent: proxy.isActive,
                          title: '代理设置',
                          subtitle: networkLabel,
                          showChevron: true,
                          onTap: () => _showProxyStatusSheet(context, proxy),
                        ),
                      ],
                    ),
                  ],
                  if (canManageAccess) ...[
                    const SizedBox(height: LumaSpacing.lg),
                    LumaGroup(
                      title: '成员与访问',
                      children: [
                        LumaTile(
                          icon: Icons.manage_accounts_outlined,
                          title: '成员与访问管理',
                          subtitle: '管理成员、媒体源授权和设备令牌',
                          showChevron: true,
                          onTap: () => context.pushNamed<void>(
                            AppRoute.accessManagement,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: LumaSpacing.lg),
                  LumaGroup(
                    title: '存储与关于',
                    children: [
                      LumaTile(
                        icon: Icons.cached_rounded,
                        title: '缓存管理',
                        subtitle:
                            '${settings.cacheSizeMb.toStringAsFixed(0)} MB 缩略图缓存',
                        trailing: LumaButton(
                          variant: LumaButtonVariant.ghost,
                          size: LumaButtonSize.small,
                          accentText: settings.cacheSizeMb > 0,
                          label: '清理',
                          onPressed: settings.cacheSizeMb == 0
                              ? null
                              : () => _clearCache(context),
                        ),
                      ),
                      if (dependencies.update.isEnabled)
                        LumaTile(
                          icon: Icons.system_update_rounded,
                          iconAccent:
                              dependencies.update.state.available != null,
                          title: '检查更新',
                          subtitle: dependencies.update.state.isChecking
                              ? '正在检查内网新版本…'
                              : dependencies.update.state.available != null
                              ? '发现新版本 v${dependencies.update.state.available!.versionName}'
                              : '当前版本 ${AppUpdateRuntimeInfo.versionName} '
                                    '(#${AppUpdateRuntimeInfo.buildNumber})',
                          showChevron: !dependencies.update.state.isChecking,
                          trailing: dependencies.update.state.isChecking
                              ? SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: surfaces.accent,
                                  ),
                                )
                              : null,
                          onTap: dependencies.update.state.isChecking
                              ? null
                              : () => _checkForUpdate(context),
                        ),
                      LumaTile(
                        icon: Icons.info_outline_rounded,
                        title: '关于${AppMetadata.displayName}',
                        subtitle: '客户端版本 ${AppMetadata.version}',
                        showChevron: true,
                        onTap: () => showAboutLumaDialog(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: LumaSpacing.xl),
                  LumaGroup(
                    children: [
                      LumaTile(
                        icon: Icons.logout_rounded,
                        title: '断开服务器',
                        destructive: true,
                        onTap: () => _disconnect(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// 查看当前会话的网络代理状态；连接期间遵循领域约束禁止直接切代理。
  Future<void> _showProxyStatusSheet(
    BuildContext context,
    VmessProxyController proxy,
  ) {
    final profileName = proxy.profile?.displayName.trim();
    final hasProfile = profileName != null && profileName.isNotEmpty;
    final statusText = proxy.isActive
        ? '运行中'
        : hasProfile
        ? '已保存，未启动'
        : '未启用';
    return showLumaSheet<void>(
      context,
      title: '代理设置',
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LumaKeyValueList(
            elevation: LumaElevationLevel.flat,
            entries: [
              LumaKeyValueEntry(
                label: '当前通道',
                value: proxy.isActive ? 'VMess 代理' : '直连',
              ),
              LumaKeyValueEntry(
                label: '已保存节点',
                value: hasProfile ? profileName : '未配置',
              ),
              LumaKeyValueEntry(label: '代理状态', value: statusText),
            ],
          ),
          const SizedBox(height: LumaSpacing.md),
          const LumaBanner(
            tone: LumaBannerTone.info,
            title: '会话连接中不可切换代理',
            message: '如需启停代理或更换节点，请先断开当前服务器，在连接页完成调整。',
          ),
        ],
      ),
    );
  }

  Future<void> _clearCache(BuildContext context) async {
    final confirmed = await showConfirmationDialog(
      context,
      title: '清理缓存？',
      message: '仅清理本机内存中的缩略图缓存，不影响服务器文件。',
      confirmLabel: '清理',
    );
    if (!confirmed || !context.mounted) return;
    AppScope.of(context).settings.clearCache();
    context.showLumaSnack('缓存已清理');
  }

  Future<void> _disconnect(BuildContext context) async {
    final confirmed = await showConfirmationDialog(
      context,
      title: '断开服务器？',
      message: '断开后将返回连接页，本次会话中的操作会被重置。',
      confirmLabel: '断开',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final dependencies = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await dependencies.disconnect();
    } on Object {
      _showCredentialCleanupFailure(messenger, dependencies.disconnect);
    }
  }

  void _showCredentialCleanupFailure(
    ScaffoldMessengerState messenger,
    Future<void> Function() disconnect,
  ) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('已断开服务器，但本机凭据未清除'),
          action: SnackBarAction(
            label: '重试',
            onPressed: () {
              unawaited(_retryCredentialCleanup(messenger, disconnect));
            },
          ),
        ),
      );
  }

  Future<void> _retryCredentialCleanup(
    ScaffoldMessengerState messenger,
    Future<void> Function() disconnect,
  ) async {
    try {
      await disconnect();
      if (!messenger.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('本机凭据已清除')));
    } on Object {
      _showCredentialCleanupFailure(messenger, disconnect);
    }
  }

  Future<void> _checkForUpdate(BuildContext context) async {
    final update = AppScope.of(context).update;
    if (!update.isEnabled) return;
    await update.checkManually();
    if (!context.mounted) return;
    final notice = update.consumeNotice();
    if (notice != null) {
      context.showLumaSnack(notice);
      return;
    }
    if (update.state.dialogVisible) {
      unawaited(presentLumaUpdateSheetIfNeeded(context, update));
    }
  }

  Future<void> _editAlias(BuildContext context) async {
    final dependencies = AppScope.of(context);
    final server = dependencies.session.server;
    if (server == null) return;
    final alias = await showServerAliasDialog(context, server.name);
    if (alias == null || !context.mounted) return;
    await dependencies.updateServerAlias(alias);
  }
}
