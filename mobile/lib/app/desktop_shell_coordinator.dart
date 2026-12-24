// 桌面壳层根协调器：连接 SettingsController、PlayerSessionController、应用退出清理回调与
// DesktopShellBridge，统一编排主窗口关闭退托盘（全屏播放自动转桌面独立小窗）、托盘恢复与彻底退出。
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/storage/desktop_preference_store.dart';
import '../features/player/player_session_controller.dart';
import 'controllers/settings_controller.dart';
import 'desktop_shell_bridge.dart';

/// 协调桌面端窗口关闭偏好、托盘生命周期与独立桌面小窗还原路由。
class DesktopShellCoordinator {
  /// 创建桌面壳层协调器；[onCleanupBeforeExit] 应在超时上限内保存播放进度并停止代理。
  DesktopShellCoordinator({
    required this.shell,
    required this.settings,
    required this.playerSession,
    required this.onCleanupBeforeExit,
    required this.onExpandPlayerRoute,
    this.onMainWindowActivated,
  });

  final DesktopShellBridge shell;
  final SettingsController settings;
  final PlayerSessionController playerSession;
  final Future<void> Function() onCleanupBeforeExit;
  final ValueChanged<String> onExpandPlayerRoute;
  final VoidCallback? onMainWindowActivated;

  DesktopCloseBehavior? _lastSyncedBehavior;
  bool _attached = false;
  bool _hidingToTray = false;
  bool _exiting = false;
  bool _disposed = false;

  /// 绑定设置监听、播放会话还原回调与原生桌面壳层事件。
  void attach() {
    if (_attached || _disposed) return;
    _attached = true;
    playerSession.onExpandFromDesktop = onExpandPlayerRoute;
    if (!shell.isSupported) return;
    settings.addListener(_handleSettingsChanged);
    shell.onCloseRequested = () => unawaited(_handleMainCloseRequested());
    shell.onExitRequested = () => unawaited(requestExit());
    shell.onMainWindowActivated = onMainWindowActivated;
    _syncCloseBehavior(force: true);
  }

  void _handleSettingsChanged() {
    _syncCloseBehavior();
  }

  void _syncCloseBehavior({bool force = false}) {
    if (_disposed || !shell.isSupported) return;
    final behavior = settings.closeBehavior;
    if (!force && behavior == _lastSyncedBehavior) return;
    _lastSyncedBehavior = behavior;
    unawaited(
      shell.configure(
        hideToTrayOnClose: behavior == DesktopCloseBehavior.hideToTray,
      ),
    );
  }

  Future<void> _handleMainCloseRequested() async {
    if (_disposed || _exiting) return;
    if (settings.closeBehavior == DesktopCloseBehavior.exitApp) {
      await requestExit();
      return;
    }
    if (_hidingToTray) return;
    _hidingToTray = true;
    try {
      await playerSession.prepareForMainWindowHideToTray();
      if (!_disposed && !_exiting) {
        await shell.hideMainWindow();
      }
    } finally {
      _hidingToTray = false;
    }
  }

  /// 执行退出前资源清理并通知原生宿主销毁托盘、小窗与主窗口。
  Future<void> requestExit() async {
    if (_disposed || _exiting) return;
    _exiting = true;
    try {
      await onCleanupBeforeExit();
    } on Object {
      // 退出前清理异常不阻塞宿主销毁窗口。
    }
    if (!_disposed && shell.isSupported) {
      await shell.confirmExit();
    }
  }

  /// 解除设置监听与原生壳层回调绑定。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_attached) {
      if (identical(playerSession.onExpandFromDesktop, onExpandPlayerRoute)) {
        playerSession.onExpandFromDesktop = null;
      }
      if (shell.isSupported) {
        settings.removeListener(_handleSettingsChanged);
        shell.onCloseRequested = null;
        shell.onExitRequested = null;
        if (identical(shell.onMainWindowActivated, onMainWindowActivated)) {
          shell.onMainWindowActivated = null;
        }
      }
    }
  }
}
