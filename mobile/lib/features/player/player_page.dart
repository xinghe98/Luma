import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_scope.dart';
import '../../core/theme.dart';
import '../../data/models/media_item.dart';
import '../shell/app_destination.dart';
import 'player_controller.dart';
import 'player_device_controls.dart';
import 'player_interaction_controller.dart';
import 'player_selection_controller.dart';
import 'player_session_controller.dart';
import 'player_system_ui.dart';
import 'widgets/player_scene.dart';

/// 播放指定媒体，并可选择忽略已保存的续播进度。
class PlayerPage extends StatefulWidget {
  /// 打开指定媒体；有首帧条目时立即启动，否则在本页加载并保留重试路径。
  const PlayerPage({
    super.key,
    required this.mediaId,
    this.initialItem,
    this.startFromBeginning = false,
  });

  final String mediaId;
  final MediaItem? initialItem;
  final bool startFromBeginning;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  PlayerController? _controller;
  PlayerSessionController? _session;
  PlayerInteractionController? _interaction;
  PlayerSelectionController? _selection;
  PlayerSystemUiSession? _systemUi;
  bool _resolved = false;
  bool _isTelevision = false;

  /// TV 后台暂停意图：控制器尚未创建（深链加载中）也生效，
  /// 创建控制器后立即施加暂停；返回前台不自动清除。
  bool _tvMustStartPaused = false;
  bool _minimizing = false;
  bool _routeLeft = false;
  bool _loading = false;
  bool _fullscreen = false;
  String? _loadError;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_resolved) return;
    _resolved = true;
    // 首次解析依赖时确定设备形态，系统 UI 会话随之创建；
    // 无 initialItem 的加载/错误路径同样先完成该初始化。
    final dependencies = AppScope.of(context);
    _isTelevision = dependencies.deviceProfile.isTelevision;
    final desktopShellSupported =
        dependencies.playerSession.desktopShell?.isSupported ?? false;
    _systemUi = PlayerSystemUiSession(
      desktop: desktopShellSupported ? true : null,
      television: _isTelevision,
    );
    if (_isTelevision) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
        _tvMustStartPaused = true;
      }
    }
    final media = dependencies.media;
    final session = dependencies.playerSession;
    final active = session.player;
    final item =
        (widget.initialItem?.id == widget.mediaId
            ? widget.initialItem
            : null) ??
        media.findById(widget.mediaId) ??
        (active?.item.id == widget.mediaId ? active!.item : null);
    if (item == null) {
      _loading = true;
      _loadMedia();
      return;
    }
    media.remember(item, notify: false);
    _startPlayer(item, session);
  }

  /// 创建或复用播放会话，并初始化当前页面独有的设备交互与系统 UI。
  void _startPlayer(MediaItem item, PlayerSessionController session) {
    if (_controller != null) return;
    session.start(item, startFromBeginning: widget.startFromBeginning);
    final controller = session.player!;
    if (_isTelevision && _tvMustStartPaused) {
      // 后台事件先于控制器创建到达：起播立即施加暂停，不自动出声。
      unawaited(controller.pause(revealControls: false));
    }
    final interaction = PlayerInteractionController(
      player: controller,
      deviceControls: const MethodChannelPlayerDeviceControls(),
    );
    _controller = controller;
    _session = session;
    _interaction = interaction;
    if (!_isTelevision) {
      session.registerActivePageMinimizer(_minimizeForTrayHide);
    }
    final dependencies = AppScope.of(context);
    final selection = PlayerSelectionController(
      player: controller,
      media: dependencies.media,
      catalog: dependencies.catalog,
    );
    _selection = selection;
    unawaited(selection.refresh());
    // TV 不读取系统亮度与软件音量，跳过设备状态初始化与恢复。
    if (!_isTelevision) unawaited(interaction.initialize());
    final mediaQuery = MediaQuery.of(context);
    unawaited(
      _enterPresentation(
        item: item,
        orientation: mediaQuery.orientation,
        shortestSide: mediaQuery.size.shortestSide,
      ),
    );
  }

  /// 进入当前平台的播放器呈现模式，并同步桌面全屏状态；TV 会话内部为空操作。
  Future<void> _enterPresentation({
    required MediaItem item,
    required Orientation orientation,
    required double shortestSide,
  }) async {
    final systemUi = _systemUi;
    if (systemUi == null) return;
    await systemUi.enter(
      portraitVideo: item.isPortrait,
      entryOrientation: orientation,
      shortestSide: shortestSide,
    );
    if (mounted && _fullscreen != systemUi.fullScreen) {
      setState(() => _fullscreen = systemUi.fullScreen);
    }
  }

  /// 深链无缓存时读取媒体；失败保留播放器尺寸和返回操作，并允许原地重试。
  Future<void> _loadMedia() async {
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    final dependencies = AppScope.of(context);
    await dependencies.media.loadDetail(widget.mediaId);
    if (!mounted || generation != _loadGeneration) return;
    final item = dependencies.media.findById(widget.mediaId);
    if (item == null) {
      setState(() {
        _loading = false;
        _loadError = dependencies.media.detailError ?? '找不到该媒体，可能已被移除。';
      });
      return;
    }
    _startPlayer(item, dependencies.playerSession);
    setState(() {
      _loading = false;
      _loadError = null;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadGeneration++;
    _selection?.dispose();
    _selection = null;
    _session?.unregisterActivePageMinimizer(_minimizeForTrayHide);
    // 收起过程中若页面被提前卸下（系统返回等），仍要进入小窗，避免无 UI 续播。
    if (_minimizing && !(_session?.minimized ?? false)) {
      unawaited(_session?.minimizeToPreferredTarget());
    }
    final interaction = _interaction;
    _interaction = null;
    if (interaction != null) {
      // TV 从未初始化设备状态（亮度/软件音量），同样跳过恢复。
      if (!_isTelevision) unawaited(interaction.restoreDeviceState());
      interaction.dispose();
    }
    _controller = null;
    _session = null;
    unawaited(_systemUi?.exit());
    super.dispose();
  }

  bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (_isTelevision) {
        // TV 后台即暂停：先记录意图（控制器未创建也生效），进度由 pause
        // 保存，不额外发一份 persistProgress；返回前台保持暂停，OK 才继续。
        _tvMustStartPaused = true;
        unawaited(_controller?.pause(revealControls: false));
        return;
      }
      if (_isIos &&
          (state == AppLifecycleState.paused ||
              state == AppLifecycleState.detached)) {
        // iOS 退后台必须停止解码与 OpenGL ES 渲染以防系统强杀；
        // pause 内部在播放转暂停时会保存进度，inactive 阶段仅持久化不打断播放。
        unawaited(_controller?.pause(revealControls: false));
      } else {
        unawaited(_controller?.persistProgress());
      }
      unawaited(_interaction?.restoreDeviceState());
    } else if (state == AppLifecycleState.resumed) {
      // TV 保持暂停，等待用户确认键继续；不自动恢复设备状态轮询。
      if (_isTelevision) return;
      unawaited(_interaction?.initialize());
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final interaction = _interaction;
    final session = _session;
    final systemUi = _systemUi;
    final extras = context.luma;
    if (controller == null || interaction == null) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: _PlayerRouteLoadingState(
          loading: _loading,
          error: _loadError,
          onRetry: _loadMedia,
          isTelevision: _isTelevision,
        ),
      );
    }
    Widget buildScene() => PlayerScene(
      controller: controller,
      interaction: interaction,
      selection: _selection,
      // 收起过程、应用内小窗尚未卸载或桌面独立小窗尚未解绑时均不挂载全屏纹理，避免双绑定。
      attachVideo:
          !_minimizing &&
          !(session?.miniSurfaceMounted ?? false) &&
          !(session?.detachedToDesktop ?? false),
      onBack: _closeAndPop,
      onMinimize: _isTelevision ? null : _minimizeAndPop,
      onRotate: systemUi != null && systemUi.canRotate
          ? () => unawaited(systemUi.rotate())
          : null,
      isTelevision: _isTelevision,
      isDesktop: systemUi?.isDesktop ?? false,
      isFullScreen: _fullscreen,
      onToggleFullScreen: systemUi != null && systemUi.isDesktop
          ? () => unawaited(_toggleFullScreen())
          : null,
      onEscape: systemUi != null && systemUi.isDesktop
          ? () => unawaited(_handleEscape())
          : _isTelevision
          ? _handleTvBack
          : null,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: extras.playerInk,
        body: _PlayerPopGuard(
          controller: controller,
          minimizing: _minimizing,
          onPopped: () {
            // 手势返回触发出栈即刻恢复进入前方向与系统栏，不等 300ms 退场动画结束。
            unawaited(_systemUi?.exit());
            unawaited(_session?.close());
          },
          // TV 返回由单一 PopScope 状态判定分层处理，与键盘 Escape 共用逻辑。
          television: _isTelevision,
          onBackRequested: _handleTvBack,
          child: session == null
              ? buildScene()
              : ListenableBuilder(
                  listenable: session,
                  builder: (_, _) => buildScene(),
                ),
        ),
      ),
    );
  }

  /// 收起播放器页面并转入桌面独立小窗或应用内悬浮小窗。
  void _minimizeAndPop() {
    if (_minimizing) return;
    // 先卸下全屏纹理，下一帧再还原窗口全屏样式、切入小窗并离开路由。
    setState(() => _minimizing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await _exitPresentationForMinimize();
      if (!mounted) return;
      await _session?.minimizeToPreferredTarget();
      if (!mounted) return;
      _leavePlayerRoute();
    });
  }

  /// 主窗口隐藏到托盘前由会话调用：先卸下全屏纹理并退出桌面全屏，再切入独立小窗并退栈；
  /// 窗口非活跃不泵帧时通过 250ms 超时兜底，确保主窗口隐藏流程不被卡住。
  Future<void> _minimizeForTrayHide() async {
    if (!mounted) return;
    if (!_minimizing) {
      setState(() => _minimizing = true);
      final frameSettled = Completer<void>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!frameSettled.isCompleted) frameSettled.complete();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      await frameSettled.future.timeout(
        const Duration(milliseconds: 250),
        onTimeout: () {},
      );
    }
    await _exitPresentationForMinimize();
    await _session?.minimizeToPreferredTarget();
    if (!mounted) return;
    _leavePlayerRoute();
  }

  Future<void> _exitPresentationForMinimize() async {
    final systemUi = _systemUi;
    if (systemUi == null) return;
    await systemUi.exit();
    if (mounted && _fullscreen != systemUi.fullScreen) {
      setState(() => _fullscreen = systemUi.fullScreen);
    }
  }

  void _leavePlayerRoute() {
    if (_routeLeft || !mounted) return;
    _routeLeft = true;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    context.go(AppDestination.landingPath(television: _isTelevision));
  }

  /// 正常返回会结束播放，避免未明确收起时继续占用解码器；
  /// 深链播放器没有来源栈时回到设备着陆页，不停留在无法退出的页面。
  void _closeAndPop() {
    unawaited(_systemUi?.exit());
    unawaited(_session?.close());
    _leavePlayerRoute();
  }

  /// TV 分层返回：速度弹窗打开时由其自身路由响应 Back；否则先隐藏可见
  /// 控制层，控制层已隐藏（或处于错误/初始化失败状态）才结束播放返回来源。
  /// 键盘 Escape 与 PopScope 共用本入口，避免双 pop。
  void _handleTvBack() {
    final controller = _controller;
    if (controller != null &&
        controller.controlsVisible &&
        controller.error == null) {
      controller.toggleControls();
      return;
    }
    _closeAndPop();
  }

  /// 切换 Windows 原生全屏，并刷新工具栏和光标状态。
  Future<void> _toggleFullScreen() async {
    final systemUi = _systemUi;
    if (systemUi == null) return;
    final fullscreen = await systemUi.toggleFullScreen();
    if (mounted && fullscreen != _fullscreen) {
      setState(() => _fullscreen = fullscreen);
    }
  }

  /// Escape 优先退出全屏，窗口模式下未锁定时才关闭播放器页面。
  Future<void> _handleEscape() async {
    final systemUi = _systemUi;
    if (systemUi != null && await systemUi.exitFullScreen()) {
      if (mounted) setState(() => _fullscreen = false);
      return;
    }
    final controller = _controller;
    if (controller != null && controller.locked) {
      controller.showLockHint();
      return;
    }
    if (mounted) _closeAndPop();
  }
}

class _PlayerRouteLoadingState extends StatelessWidget {
  const _PlayerRouteLoadingState({
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.isTelevision,
  });

  final bool loading;
  final String? error;
  final Future<void> Function() onRetry;
  final bool isTelevision;

  @override
  Widget build(BuildContext context) {
    final extras = context.luma;
    final navigator = Navigator.of(context);
    final canPop = navigator.canPop();
    return Scaffold(
      backgroundColor: extras.playerInk,
      appBar: AppBar(
        backgroundColor: extras.playerInk,
        foregroundColor: extras.onPlayerInk,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: canPop
            ? null
            : BackButton(
                onPressed: () => context.go(
                  AppDestination.landingPath(television: isTelevision),
                ),
              ),
        title: const Text('播放器'),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.black),
          if (loading)
            Semantics(
              label: '正在加载媒体',
              liveRegion: true,
              child: const Align(
                alignment: Alignment.topCenter,
                child: LinearProgressIndicator(minHeight: 2),
              ),
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(LumaSpacing.lg),
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        error ?? '找不到该媒体，可能已被移除。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: extras.onPlayerInkMuted),
                      ),
                      const SizedBox(height: LumaSpacing.md),
                      FilledButton(onPressed: onRetry, child: const Text('重试')),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// 仅在锁定状态变化时重建 PopScope，播放进度更新不会重建整个视频场景。
// TV 恒拦截系统返回，由 [onBackRequested] 分层处理（隐藏控制层 → 结束播放）。
class _PlayerPopGuard extends StatefulWidget {
  const _PlayerPopGuard({
    required this.controller,
    required this.minimizing,
    required this.onPopped,
    required this.child,
    this.television = false,
    this.onBackRequested,
  });

  final PlayerController controller;
  final bool minimizing;
  final VoidCallback onPopped;
  final Widget child;
  final bool television;
  final VoidCallback? onBackRequested;

  @override
  State<_PlayerPopGuard> createState() => _PlayerPopGuardState();
}

class _PlayerPopGuardState extends State<_PlayerPopGuard> {
  late bool _locked;

  @override
  void initState() {
    super.initState();
    _locked = widget.controller.locked;
    widget.controller.addListener(_syncLock);
  }

  @override
  void didUpdateWidget(covariant _PlayerPopGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_syncLock);
    _locked = widget.controller.locked;
    widget.controller.addListener(_syncLock);
  }

  void _syncLock() {
    final locked = widget.controller.locked;
    if (locked == _locked || !mounted) return;
    setState(() => _locked = locked);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncLock);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // TV 恒拦截返回，分层逻辑交给 onBackRequested；普通端锁定时拦截。
    canPop: widget.television ? false : !_locked,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        if (!widget.minimizing) {
          widget.onPopped();
        }
        return;
      }
      if (widget.television) {
        widget.onBackRequested?.call();
        return;
      }
      widget.controller.showLockHint();
    },
    child: widget.child,
  );
}
