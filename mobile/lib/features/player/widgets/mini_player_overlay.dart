// 应用内悬浮小窗，复用当前播放会话并提供拖动、播放、关闭和还原入口。
// 挂在 MaterialApp.builder 根 Stack 最上层，盖过路由页与图片预览等 Dialog。
// 不依赖 Navigator Overlay（根层无 Overlay），避免 Tooltip/InkWell 报错。
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../player_controller.dart';
import '../player_session_controller.dart';
import 'player_control_button.dart';
import 'player_video_surface.dart';

bool get _isDesktopPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);

class MiniPlayerOverlay extends StatelessWidget {
  /// 根据会话状态显示小窗，并由调用方负责打开对应的全屏路由。
  const MiniPlayerOverlay({
    super.key,
    required this.session,
    required this.onExpand,
    this.interactive = true,
    this.isDesktop,
  });

  final PlayerSessionController session;
  final ValueChanged<String> onExpand;
  final bool interactive;

  /// 可选覆盖桌面交互模式；默认按当前目标平台判断。
  final bool? isDesktop;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final player = session.player;
      // 桌面原生独立小窗激活期间不重复挂载应用内小窗，移动端或降级回退时照常渲染。
      if (!session.inAppMinimized || player == null) {
        return const SizedBox.shrink();
      }
      final card = _MiniPlayerCard(
        session: session,
        controller: player,
        isDesktop: isDesktop ?? _isDesktopPlatform,
        onClose: () => unawaited(session.close()),
        onExpand: () {
          // 先卸小窗纹理并隐藏，再推全屏页挂载，避免双绑定。
          session.expand();
          onExpand(player.item.id);
        },
      );
      return interactive ? card : IgnorePointer(child: card);
    },
  );
}

class _MiniPlayerCard extends StatefulWidget {
  const _MiniPlayerCard({
    required this.session,
    required this.controller,
    required this.isDesktop,
    required this.onClose,
    required this.onExpand,
  });

  final PlayerSessionController session;
  final PlayerController controller;
  final bool isDesktop;
  final VoidCallback onClose;
  final VoidCallback onExpand;

  @override
  State<_MiniPlayerCard> createState() => _MiniPlayerCardState();
}

class _MiniPlayerCardState extends State<_MiniPlayerCard> {
  Offset _dragOffset = Offset.zero;
  double _scale = 1;
  double _scaleAtStart = 1;
  final Set<int> _activePointers = <int>{};
  int? _tapPointer;
  PointerDeviceKind? _tapPointerKind;
  Offset? _tapStartPosition;
  bool _canRevealControls = false;
  Offset? _doubleTapPosition;
  String? _feedback;
  Timer? _feedbackTimer;
  bool _controlsVisible = false;
  Timer? _tapTimer;

  @override
  void initState() {
    super.initState();
    widget.session.setMiniSurfaceMounted(true);
  }

  @override
  void didUpdateWidget(covariant _MiniPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.setMiniSurfaceMounted(false);
      widget.session.setMiniSurfaceMounted(true);
    }
  }

  @override
  void dispose() {
    widget.session.setMiniSurfaceMounted(false);
    _feedbackTimer?.cancel();
    _tapTimer?.cancel();
    super.dispose();
  }

  /// 按小窗宽度把双击分成快退、播放暂停和快进三个区域。
  void _handleDoubleTap(double width) {
    _tapTimer?.cancel();
    _tapTimer = null;
    if (widget.isDesktop &&
        _tapPointerKind != PointerDeviceKind.touch &&
        _tapPointerKind != PointerDeviceKind.stylus) {
      widget.onExpand();
      return;
    }
    final x = _doubleTapPosition?.dx ?? width / 2;
    if (x < width / 3) {
      _seekBy(-10);
    } else if (x > width * 2 / 3) {
      _seekBy(10);
    } else {
      _togglePlay();
    }
  }

  /// 调整当前播放位置，并显示不会遮挡画面太久的操作反馈。
  void _seekBy(int seconds) {
    widget.controller.seekBy(seconds, revealControls: false);
    _showFeedback(seconds < 0 ? '快退 10 秒' : '快进 10 秒');
  }

  /// 切换播放状态，并用当前动作而非结果图标说明反馈。
  void _togglePlay() {
    final wasPlaying = widget.controller.playing;
    widget.controller.togglePlay();
    _showFeedback(wasPlaying ? '已暂停' : '继续播放');
  }

  void _showFeedback(String message) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = message);
    _feedbackTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  /// 切换小窗操作按钮的显示状态。
  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
  }

  /// 等待双击识别结束，避免双击手势同时切换操作按钮；桌面触屏点按同样允许唤出按钮。
  void _scheduleControlToggle(PointerDeviceKind? kind) {
    if (widget.isDesktop &&
        kind != PointerDeviceKind.touch &&
        kind != PointerDeviceKind.stylus) {
      return;
    }
    _tapTimer?.cancel();
    _tapTimer = Timer(const Duration(milliseconds: 100), () {
      if (mounted) _toggleControls();
    });
  }

  /// 仅把未移动的单指触点视为点击，避免拖动和缩放也打开控制层。
  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointers.isEmpty) {
      _tapPointer = event.pointer;
      _tapPointerKind = event.kind;
      _tapStartPosition = event.localPosition;
      _canRevealControls = true;
    }
    _activePointers.add(event.pointer);
    if (_activePointers.length > 1) _canRevealControls = false;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _tapPointer || _tapStartPosition == null) return;
    if ((event.localPosition - _tapStartPosition!).distance > 18) {
      _canRevealControls = false;
    }
  }

  void _handlePointerEnd(PointerEvent event) {
    final shouldReveal = event.pointer == _tapPointer && _canRevealControls;
    final kind = _tapPointerKind;
    _activePointers.remove(event.pointer);
    if (shouldReveal) _scheduleControlToggle(kind);
    if (_activePointers.isEmpty) {
      _tapPointer = null;
      _tapStartPosition = null;
      _canRevealControls = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final isDesktop = widget.isDesktop;
    final baseWidth = (mediaQuery.size.width - LumaSpacing.lg * 2)
        .clamp(160.0, isDesktop ? 320.0 : 280.0)
        .toDouble();
    final compactWidth = isDesktop
        ? baseWidth.clamp(240.0, 320.0).toDouble()
        : (baseWidth < 220 ? baseWidth : 220.0);
    final maxScale = (mediaQuery.size.width - LumaSpacing.md) / compactWidth;
    final scale = _scale.clamp(0.8, maxScale.clamp(1.0, 1.7)).toDouble();
    final width = compactWidth * scale;
    final height = width / 1.6;
    final hasBottomNav =
        mediaQuery.size.width < LumaLayout.navigationRailBreakpoint;
    final safeBottom =
        mediaQuery.padding.bottom +
        (hasBottomNav ? LumaLayout.navigationBarHeight : 0);
    final base = Offset(
      mediaQuery.size.width - width - LumaSpacing.md,
      mediaQuery.size.height - height - safeBottom - LumaSpacing.md,
    );
    final position = _clampPosition(
      base + _dragOffset,
      mediaQuery.size,
      Size(width, height),
    );
    final colors = Theme.of(context).colorScheme;
    return Positioned(
      key: const ValueKey('mini-player-card'),
      left: position.dx,
      top: position.dy,
      width: width,
      height: height,
      child: Semantics(
        container: true,
        label: '正在小窗播放：${widget.controller.item.title}',
        hint: isDesktop
            ? '鼠标拖动可移动，右下角可缩放，双击还原播放器'
            : '单击显示或隐藏操作按钮；拖动移动，双指缩放；双击左侧快退、中间播放暂停、右侧快进',
        child: MouseRegion(
          cursor: isDesktop ? SystemMouseCursors.move : MouseCursor.defer,
          onEnter: isDesktop
              ? (_) => setState(() => _controlsVisible = true)
              : null,
          onExit: isDesktop
              ? (_) => setState(() => _controlsVisible = false)
              : null,
          child: Material(
            color: colors.surfaceContainerHighest,
            elevation: 8,
            shadowColor: Colors.black.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(LumaRadii.medium),
            clipBehavior: Clip.antiAlias,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (_) => _scaleAtStart = _scale,
              onScaleUpdate: (details) {
                setState(() {
                  _dragOffset += details.focalPointDelta;
                  _scale = (_scaleAtStart * details.scale)
                      .clamp(0.8, maxScale.clamp(1.0, 1.7))
                      .toDouble();
                });
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 小窗可见时独占纹理；全屏页在 minimize 前会先卸下 VideoPlayer。
                  PlayerVideoSurface(
                    controller: widget.controller,
                    attachVideo: true,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LumaGradients.bottomScrim(LumaColors.playerInk),
                    ),
                  ),
                  Positioned.fill(
                    child: Semantics(
                      button: true,
                      label: _controlsVisible ? '隐藏小窗操作按钮' : '显示小窗操作按钮',
                      onTap: _toggleControls,
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: _handlePointerDown,
                        onPointerMove: _handlePointerMove,
                        onPointerUp: _handlePointerEnd,
                        onPointerCancel: _handlePointerEnd,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTapDown: (details) =>
                              _doubleTapPosition = details.localPosition,
                          onDoubleTap: () => _handleDoubleTap(width),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: IgnorePointer(
                      child: AnimatedSwitcher(
                        duration: LumaMotion.forContext(
                          context,
                          LumaMotion.fast,
                        ),
                        child: _feedback == null
                            ? const SizedBox.shrink(
                                key: ValueKey('mini-player-feedback-empty'),
                              )
                            : Semantics(
                                key: ValueKey(_feedback),
                                liveRegion: true,
                                label: _feedback,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.surface.withValues(
                                      alpha: 0.9,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      LumaRadii.small,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: LumaSpacing.sm,
                                      vertical: LumaSpacing.xs,
                                    ),
                                    child: Text(
                                      _feedback!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(color: colors.onSurface),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: ExcludeSemantics(
                      excluding: !_controlsVisible,
                      child: AnimatedOpacity(
                        key: const ValueKey('mini-player-controls'),
                        opacity: _controlsVisible ? 1 : 0,
                        duration: LumaMotion.forContext(
                          context,
                          LumaMotion.fast,
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              top: LumaSpacing.xxs,
                              left: LumaSpacing.xxs,
                              child: PlayerControlButton(
                                tooltip: '还原全屏播放器',
                                icon: Icons.fullscreen_rounded,
                                iconSize: LumaIconSize.inline,
                                onPressed: widget.onExpand,
                              ),
                            ),
                            Positioned(
                              top: LumaSpacing.xxs,
                              right: LumaSpacing.xxs,
                              child: PlayerControlButton(
                                tooltip: '关闭小窗播放器',
                                icon: Icons.close_rounded,
                                iconSize: LumaIconSize.inline,
                                onPressed: widget.onClose,
                              ),
                            ),
                            Positioned(
                              left: LumaSpacing.xxs,
                              right: LumaSpacing.xxs,
                              bottom: LumaSpacing.xxs,
                              child: ListenableBuilder(
                                listenable: widget.controller,
                                builder: (context, _) => Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    PlayerControlButton(
                                      tooltip: '快退 10 秒',
                                      icon: Icons.replay_10_rounded,
                                      iconSize: LumaIconSize.inline,
                                      onPressed: () => _seekBy(-10),
                                    ),
                                    PlayerControlButton(
                                      tooltip: widget.controller.playing
                                          ? '暂停'
                                          : '播放',
                                      icon: widget.controller.playing
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      iconSize: LumaIconSize.inline,
                                      onPressed: _togglePlay,
                                    ),
                                    PlayerControlButton(
                                      tooltip: '快进 10 秒',
                                      icon: Icons.forward_10_rounded,
                                      iconSize: LumaIconSize.inline,
                                      onPressed: () => _seekBy(10),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (isDesktop)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeUpLeftDownRight,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (details) {
                            setState(() {
                              _scale =
                                  (_scale + details.delta.dx / compactWidth)
                                      .clamp(0.8, maxScale.clamp(1.0, 1.7))
                                      .toDouble();
                            });
                          },
                          child: const SizedBox.square(
                            dimension: 28,
                            child: Icon(
                              Icons.open_in_full_rounded,
                              size: 14,
                              color: LumaColors.onPlayerInk,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Offset _clampPosition(Offset position, Size viewport, Size card) {
    final minX = LumaSpacing.xs;
    final minY = LumaSpacing.xs;
    final maxX = (viewport.width - card.width - LumaSpacing.xs)
        .clamp(minX, double.infinity)
        .toDouble();
    final maxY = (viewport.height - card.height - LumaSpacing.xs)
        .clamp(minY, double.infinity)
        .toDouble();
    return Offset(position.dx.clamp(minX, maxX), position.dy.clamp(minY, maxY));
  }
}
