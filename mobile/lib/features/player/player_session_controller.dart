// 应用级播放会话，持有跨全屏播放器、应用内悬浮小窗和桌面独立小窗复用的解码器。
// 页面只负责展示和交互，关闭会话时才停止播放并释放资源。
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../app/controllers/media_controller.dart';
import '../../app/desktop_shell_bridge.dart';
import '../../data/api/api_session.dart';
import '../../data/models/media_item.dart';
import '../../data/proxy/loopback_media_relay.dart';
import 'player_controller.dart';

class PlayerSessionController extends ChangeNotifier {
  /// 创建播放会话；媒体控制器和会话信息用于创建底层播放器。
  /// 播放器关闭并完成进度同步后，会通过回调标记关联作品需要刷新。
  /// 可选注入 [desktopShell] 以支持桌面原生独立小窗与托盘状态同步。
  PlayerSessionController({
    required MediaController media,
    required ApiSession apiSession,
    ValueChanged<String?>? onCatalogInvalidated,
    MediaRequestRouter? mediaRequestRouter,
    bool preferDirectHardwareDecoding = false,
    DesktopShellBridge? desktopShell,
    this.onExpandFromDesktop,
    @visibleForTesting
    PlayerController Function(MediaItem item, {bool startFromBeginning})?
    debugPlayerFactory,
  }) : _media = media,
       _apiSession = apiSession,
       _preferDirectHardwareDecoding = preferDirectHardwareDecoding,
       _mediaRequestRouter =
           mediaRequestRouter ?? const DirectMediaRequestRouter(),
       _onCatalogInvalidated = onCatalogInvalidated,
       _debugPlayerFactory = debugPlayerFactory {
    if (desktopShell != null) {
      attachDesktopShell(desktopShell);
    }
  }

  final MediaController _media;
  final ApiSession _apiSession;
  final MediaRequestRouter _mediaRequestRouter;
  final bool _preferDirectHardwareDecoding;
  final ValueChanged<String?>? _onCatalogInvalidated;
  final PlayerController Function(MediaItem item, {bool startFromBeginning})?
  _debugPlayerFactory;

  /// 从桌面独立小窗或主窗口还原播放页时触发的路由跳转回调，参数为媒体 ID。
  ValueChanged<String>? onExpandFromDesktop;

  DesktopShellBridge? _desktopShell;
  DesktopPlaybackSnapshot? _lastSentSnapshot;
  Future<void> Function()? _activePageMinimizer;
  Future<void>? _minimizingToDesktopFuture;
  PlayerController? _player;
  bool _minimized = false;
  bool _detachedToDesktop = false;
  bool _miniSurfaceMounted = false;
  bool _notifyScheduled = false;
  bool _disposed = false;

  /// 当前关联的桌面壳层桥接；移动端或未接入时为 null。
  DesktopShellBridge? get desktopShell => _desktopShell;

  /// 绑定或替换桌面壳层桥接，自动接管独立小窗动作回调并同步当前播放快照。
  void attachDesktopShell(DesktopShellBridge? shell) {
    if (identical(_desktopShell, shell)) return;
    final previous = _desktopShell;
    if (identical(previous?.onPipAction, _handleDesktopPipAction)) {
      previous?.onPipAction = null;
    }
    _desktopShell = shell;
    _lastSentSnapshot = null;
    if (_disposed || shell == null) return;
    shell.onPipAction = _handleDesktopPipAction;
    if (_player != null) {
      _pushPlaybackSnapshot(force: true);
    }
  }

  /// 当前播放控制器；没有活动会话时为 null。
  PlayerController? get player => _player;

  /// 会话是否已离开全屏路由并处于应用内小窗或桌面独立小窗模式。
  bool get minimized => (_minimized || _detachedToDesktop) && _player != null;

  /// 应用内 `MiniPlayerOverlay` 是否应当渲染；桌面独立小窗激活时为 false，避免双小窗叠加。
  bool get inAppMinimized =>
      _minimized && !_detachedToDesktop && _player != null;

  /// 当前视频是否已分离到桌面原生独立小窗渲染。
  bool get detachedToDesktop => _detachedToDesktop && _player != null;

  /// 小窗的视频渲染层是否仍在组件树中；为 true 时全屏页延后一帧挂载纹理，避免双绑定。
  bool get miniSurfaceMounted => _miniSurfaceMounted;

  /// 记录小窗视频层的挂载状态；卸载时通知等待接管纹理的全屏页。
  void setMiniSurfaceMounted(bool mounted) {
    if (_miniSurfaceMounted == mounted) return;
    _miniSurfaceMounted = mounted;
    if (!mounted) _notifySafely();
  }

  /// 应用进入非活跃或后台且当前处于悬浮小窗模式时保存播放进度。
  ///
  /// 在 iOS 真正退后台（[AppLifecycleState.paused] 或
  /// [AppLifecycleState.detached]）时同时暂停播放，防止后台 OpenGL ES 渲染被
  /// 系统强杀，并保持控制器播放状态与进度一致；未传 [state] 或其他平台仅持久化进度。
  Future<void> onAppBackgrounded({AppLifecycleState? state}) async {
    final active = _player;
    if (!minimized || active == null) return;
    final shouldPauseOnIosBackground =
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached);
    if (shouldPauseOnIosBackground) {
      await active.pause(revealControls: false);
      return;
    }
    await active.persistProgress();
  }

  /// 以指定媒体启动或复用会话；同媒体从头播放会重置现有解码器位置。
  /// 若此前处于桌面独立小窗，会自动解绑外部窗口并隐藏原生小窗后回到主窗口播放。
  void start(MediaItem item, {bool startFromBeginning = false}) {
    final active = _player;
    if (active != null && active.item.id == item.id) {
      if (startFromBeginning) active.restartFromBeginning();
      if (_detachedToDesktop) {
        _detachedToDesktop = false;
        _minimized = false;
        unawaited(_detachPipForActivePlayer(active));
        _pushPlaybackSnapshot(force: true);
        _notifySafely();
        return;
      }
      // 已在全屏会话中则无需通知，避免 didChangeDependencies 期间 markNeedsBuild。
      if (!_minimized) return;
      _minimized = false;
      _pushPlaybackSnapshot(force: true);
      _notifySafely();
      return;
    }
    if (active != null) {
      active.removeListener(_handlePlayerChanged);
      final wasDetached = _detachedToDesktop;
      _player = null;
      _minimized = false;
      _detachedToDesktop = false;
      _notifySafely();
      // 新媒体的启动不等待旧解码器的网络进度同步。
      unawaited(_shutdownAndInvalidate(active, detachPip: wasDetached));
    }
    final player =
        _debugPlayerFactory?.call(
          item,
          startFromBeginning: startFromBeginning,
        ) ??
        PlayerController(
          item: item,
          media: _media,
          apiSession: _apiSession,
          mediaRequestRouter: _mediaRequestRouter,
          startFromBeginning: startFromBeginning,
          preferDirectHardwareDecoding: _preferDirectHardwareDecoding,
        );
    _player = player;
    _minimized = false;
    _detachedToDesktop = false;
    player.addListener(_handlePlayerChanged);
    player.start();
    _pushPlaybackSnapshot(force: true);
    _notifySafely();
  }

  /// 收起全屏界面并保留应用内悬浮小窗会话。
  void minimize() {
    if (_player == null || minimized) return;
    _minimized = true;
    _pushPlaybackSnapshot(force: true);
    _notifySafely();
  }

  /// 优先收起到桌面原生独立小窗；不支持或原生窗口创建失败时自动降级为应用内悬浮小窗。
  Future<void> minimizeToPreferredTarget() {
    final active = _player;
    if (_disposed || active == null) return Future<void>.value();
    final shell = _desktopShell;
    if (shell == null || !shell.isSupported) {
      minimize();
      return Future<void>.value();
    }
    if (_detachedToDesktop) return Future<void>.value();
    final inflight = _minimizingToDesktopFuture;
    if (inflight != null) return inflight;
    final future = _minimizeToDesktop(active, shell);
    _minimizingToDesktopFuture = future;
    return future;
  }

  Future<void> _minimizeToDesktop(
    PlayerController active,
    DesktopShellBridge shell,
  ) async {
    try {
      final durationMs = active.duration.inMilliseconds;
      final safeDurationMs = durationMs > 0 ? durationMs : 0;
      final rawPositionMs = active.position.inMilliseconds;
      final safePositionMs = safeDurationMs > 0
          ? rawPositionMs.clamp(0, safeDurationMs)
          : (rawPositionMs > 0 ? rawPositionMs : 0);
      final hwnd = await shell.showPip(
        aspectRatio: _resolveAspectRatio(active.item),
        title: active.item.title,
        playing: active.playing,
        muted: active.muted,
        positionMs: safePositionMs,
        durationMs: safeDurationMs,
      );
      if (_disposed || !identical(_player, active)) {
        if (hwnd != null && hwnd > 0) {
          unawaited(shell.hidePip());
        }
        return;
      }
      if (hwnd != null && hwnd > 0) {
        _detachedToDesktop = true;
        _minimized = true;
        _notifySafely();
        await active.setExternalVideoWindow(hwnd);
        if (!_disposed && identical(_player, active)) {
          _pushPlaybackSnapshot(force: true);
        }
        return;
      }
      // 原生独立小窗创建失败时无缝回退为应用内悬浮小窗，不丢失播放画面。
      _detachedToDesktop = false;
      _minimized = true;
      _pushPlaybackSnapshot(force: true);
      _notifySafely();
    } finally {
      _minimizingToDesktopFuture = null;
    }
  }

  /// 将小窗切回全屏展示，路由跳转由调用方执行。
  void expand() {
    if (!minimized) return;
    final active = _player;
    final wasDetached = _detachedToDesktop;
    _minimized = false;
    _detachedToDesktop = false;
    if (wasDetached && active != null) {
      unawaited(_detachPipForActivePlayer(active));
    }
    _pushPlaybackSnapshot(force: true);
    _notifySafely();
  }

  /// 从桌面独立小窗还原至主窗口全屏播放页：
  /// 先切回 `vo=libmpv` 解绑外部窗口，再隐藏小窗、唤起主窗口并触发路由导航。
  Future<void> expandFromDesktop() async {
    final active = _player;
    if (_disposed || active == null) return;
    if (!detachedToDesktop) {
      if (inAppMinimized) {
        expand();
        onExpandFromDesktop?.call(active.item.id);
      }
      return;
    }
    await active.setExternalVideoWindow(null);
    await _desktopShell?.hidePip();
    if (_disposed || !identical(_player, active)) return;
    _detachedToDesktop = false;
    _minimized = false;
    _notifySafely();
    _pushPlaybackSnapshot(force: true);
    await _desktopShell?.showMainWindow();
    if (!_disposed && identical(_player, active)) {
      onExpandFromDesktop?.call(active.item.id);
    }
  }

  /// 注册当前挂载的播放器页面收起处理器，供主窗口隐藏到托盘前协调卸载纹理与退栈。
  void registerActivePageMinimizer(Future<void> Function() handler) {
    _activePageMinimizer = handler;
  }

  /// 注销播放器页面收起处理器；仅当仍是当前注册的处理器时才清除。
  void unregisterActivePageMinimizer(Future<void> Function() handler) {
    if (_activePageMinimizer == handler) {
      _activePageMinimizer = null;
    }
  }

  /// 主窗口点击关闭隐藏到托盘前调用：全屏播放态自动转入独立桌面小窗，已在小窗态保持不动。
  Future<void> prepareForMainWindowHideToTray() async {
    if (_disposed || _player == null || minimized) return;
    final handler = _activePageMinimizer;
    if (handler != null) {
      await handler();
      if (_disposed || _player == null || minimized) return;
    }
    await minimizeToPreferredTarget();
  }

  /// 停止当前会话并保存进度；断开服务器时可跳过随后无意义的作品刷新。
  Future<void> close({bool invalidateCatalog = true}) async {
    final player = _player;
    if (player == null) return;
    player.removeListener(_handlePlayerChanged);
    final wasDetached = _detachedToDesktop;
    _player = null;
    _minimized = false;
    _detachedToDesktop = false;
    _notifySafely();
    _pushPlaybackSnapshot(force: true);
    if (wasDetached) {
      await player.setExternalVideoWindow(null);
      unawaited(_desktopShell?.hidePip());
    }
    await player.shutdown();
    if (invalidateCatalog) {
      _onCatalogInvalidated?.call(player.item.catalogItemId);
    }
  }

  Future<void> _detachPipForActivePlayer(PlayerController target) async {
    await target.setExternalVideoWindow(null);
    if (!_disposed && !_detachedToDesktop) {
      await _desktopShell?.hidePip();
    }
  }

  /// 保存旧播放器进度后标记关联作品过期，不阻塞新媒体起播。
  Future<void> _shutdownAndInvalidate(
    PlayerController player, {
    bool detachPip = false,
  }) async {
    if (detachPip) {
      await player.setExternalVideoWindow(null);
      if (!_disposed && !_detachedToDesktop) {
        await _desktopShell?.hidePip();
      }
    }
    await player.shutdown();
    if (!_disposed) _onCatalogInvalidated?.call(player.item.catalogItemId);
  }

  void _handleDesktopPipAction(DesktopPipAction action) {
    if (_disposed) return;
    final active = _player;
    switch (action.type) {
      case DesktopPipActionType.togglePlay:
        active?.togglePlay(revealControls: false);
      case DesktopPipActionType.seekBackward:
        active?.seekBy(-10, revealControls: false);
      case DesktopPipActionType.seekForward:
        active?.seekBy(10, revealControls: false);
      case DesktopPipActionType.seekFraction:
        active?.seekToFraction(action.value ?? 0);
        _pushPlaybackSnapshot(force: true);
      case DesktopPipActionType.volumeDelta:
        if (active != null) {
          active.setLocalVolume(active.volume + (action.value ?? 0));
        }
      case DesktopPipActionType.toggleMute:
        active?.toggleMute();
      case DesktopPipActionType.expand:
        unawaited(expandFromDesktop());
      case DesktopPipActionType.close:
        unawaited(close());
    }
  }

  void _handlePlayerChanged() {
    _pushPlaybackSnapshot();
  }

  void _pushPlaybackSnapshot({bool force = false}) {
    final shell = _desktopShell;
    if (_disposed || shell == null || !shell.isSupported) return;
    final active = _player;
    final DesktopPlaybackSnapshot snapshot;
    if (active == null) {
      snapshot = DesktopPlaybackSnapshot.inactive;
    } else {
      final durationMs = active.duration.inMilliseconds;
      final safeDurationMs = durationMs > 0 ? durationMs : 0;
      final rawPositionMs = active.position.inMilliseconds;
      final safePositionMs = safeDurationMs > 0
          ? rawPositionMs.clamp(0, safeDurationMs)
          : (rawPositionMs > 0 ? rawPositionMs : 0);
      snapshot = DesktopPlaybackSnapshot(
        active: true,
        playing: active.playing,
        muted: active.muted,
        detached: detachedToDesktop,
        title: active.item.title,
        positionMs: safePositionMs,
        durationMs: safeDurationMs,
        aspectRatio: _resolveAspectRatio(active.item),
      );
    }

    final previous = _lastSentSnapshot;
    if (!force && previous != null) {
      if (previous == snapshot) return;
      final structuralChanged =
          previous.active != snapshot.active ||
          previous.playing != snapshot.playing ||
          previous.muted != snapshot.muted ||
          previous.detached != snapshot.detached ||
          previous.title != snapshot.title ||
          previous.durationMs != snapshot.durationMs ||
          (previous.aspectRatio - snapshot.aspectRatio).abs() > 0.0001;
      if (!structuralChanged) {
        final atBoundary =
            snapshot.positionMs == 0 ||
            (snapshot.durationMs > 0 &&
                snapshot.positionMs >= snapshot.durationMs);
        if (!atBoundary &&
            (snapshot.positionMs - previous.positionMs).abs() < 250) {
          return;
        }
      }
    }
    _lastSentSnapshot = snapshot;
    unawaited(shell.updatePlaybackState(snapshot));
  }

  static double _resolveAspectRatio(MediaItem item) {
    final ratio = item.aspectRatio;
    return ratio.isFinite && ratio > 0 ? ratio : 16 / 9;
  }

  /// build 阶段合并为帧末一次通知，避免「setState during build」。
  /// 状态字段仍同步更新；仅 UI 订阅推迟，不会丢最终态。
  void _notifySafely() {
    if (_disposed) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      if (_notifyScheduled) return;
      _notifyScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _notifyScheduled = false;
        if (!_disposed) notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _activePageMinimizer = null;
    final shell = _desktopShell;
    if (identical(shell?.onPipAction, _handleDesktopPipAction)) {
      shell?.onPipAction = null;
    }
    final player = _player;
    final wasDetached = _detachedToDesktop;
    _player = null;
    _minimized = false;
    _detachedToDesktop = false;
    _miniSurfaceMounted = false;
    if (player != null) {
      player.removeListener(_handlePlayerChanged);
      player.dispose();
    }
    if (wasDetached && shell != null && shell.isSupported) {
      unawaited(shell.hidePip());
    }
    super.dispose();
  }
}
