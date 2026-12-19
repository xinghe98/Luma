// 应用级播放会话，持有跨全屏播放器和悬浮小窗复用的解码器。
// 页面只负责展示和交互，关闭会话时才停止播放并释放资源。
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../app/controllers/media_controller.dart';
import '../../data/api/api_session.dart';
import '../../data/models/media_item.dart';
import '../../data/proxy/loopback_media_relay.dart';
import 'player_controller.dart';

class PlayerSessionController extends ChangeNotifier {
  /// 创建播放会话；媒体控制器和会话信息用于创建底层播放器。
  /// 播放器关闭并完成进度同步后，会通过回调标记关联作品需要刷新。
  /// 可为电视优先尝试直接硬解；实际平台支持与兼容回退由播放器判断。
  PlayerSessionController({
    required MediaController media,
    required ApiSession apiSession,
    ValueChanged<String?>? onCatalogInvalidated,
    MediaRequestRouter? mediaRequestRouter,
    bool preferDirectHardwareDecoding = false,
    @visibleForTesting
    PlayerController Function(MediaItem item, {bool startFromBeginning})?
    debugPlayerFactory,
  }) : _media = media,
       _apiSession = apiSession,
       _preferDirectHardwareDecoding = preferDirectHardwareDecoding,
       _mediaRequestRouter =
           mediaRequestRouter ?? const DirectMediaRequestRouter(),
       _onCatalogInvalidated = onCatalogInvalidated,
       _debugPlayerFactory = debugPlayerFactory;

  final MediaController _media;
  final ApiSession _apiSession;
  final MediaRequestRouter _mediaRequestRouter;
  final bool _preferDirectHardwareDecoding;
  final ValueChanged<String?>? _onCatalogInvalidated;
  final PlayerController Function(MediaItem item, {bool startFromBeginning})?
  _debugPlayerFactory;
  PlayerController? _player;
  bool _minimized = false;
  bool _miniSurfaceMounted = false;
  bool _notifyScheduled = false;
  bool _disposed = false;

  /// 当前播放控制器；没有活动会话时为 null。
  PlayerController? get player => _player;

  /// 小窗是否应显示在应用根层之上。
  bool get minimized => _minimized && _player != null;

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
  void start(MediaItem item, {bool startFromBeginning = false}) {
    final active = _player;
    if (active != null && active.item.id == item.id) {
      if (startFromBeginning) active.restartFromBeginning();
      // 已在全屏会话中则无需通知，避免 didChangeDependencies 期间 markNeedsBuild。
      if (!_minimized) return;
      _minimized = false;
      _notifySafely();
      return;
    }
    if (active != null) {
      _player = null;
      _minimized = false;
      _notifySafely();
      // 新媒体的启动不等待旧解码器的网络进度同步。
      _shutdownAndInvalidate(active);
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
    player.start();
    _notifySafely();
  }

  /// 收起全屏界面并保留正在播放的会话。
  void minimize() {
    if (_player == null || _minimized) return;
    _minimized = true;
    _notifySafely();
  }

  /// 将小窗切回全屏展示，路由跳转由调用方执行。
  void expand() {
    if (!minimized) return;
    _minimized = false;
    _notifySafely();
  }

  /// 停止当前会话并保存进度；断开服务器时可跳过随后无意义的作品刷新。
  Future<void> close({bool invalidateCatalog = true}) async {
    final player = _player;
    if (player == null) return;
    _player = null;
    _minimized = false;
    _notifySafely();
    await player.shutdown();
    if (invalidateCatalog) {
      _onCatalogInvalidated?.call(player.item.catalogItemId);
    }
  }

  /// 保存旧播放器进度后标记关联作品过期，不阻塞新媒体起播。
  Future<void> _shutdownAndInvalidate(PlayerController player) async {
    await player.shutdown();
    if (!_disposed) _onCatalogInvalidated?.call(player.item.catalogItemId);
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
    final player = _player;
    _player = null;
    _minimized = false;
    _miniSurfaceMounted = false;
    if (player != null) player.dispose();
    super.dispose();
  }
}
