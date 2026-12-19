// 播放器的视频画面，供全屏场景与悬浮小窗复用同一个 libmpv 视频输出。
// 同一时刻只允许一个宿主挂载 Video，避免平台纹理被重复绑定后失效。
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../shared/media/media_artwork.dart';
import '../player_controller.dart';

class PlayerVideoSurface extends StatefulWidget {
  /// 显示已初始化的视频；[attachVideo] 为 false 时不挂载纹理，仅保留占位。
  ///
  /// [keepAwake] 在挂载 [Video] 期间保持屏幕常亮（移动端全屏播放与 TV 传 true），
  /// 卸载时由 [Video] 自行释放；[pauseUponEnteringBackground] 为 null 时在 iOS
  /// 默认开启，避免退后台继续 OpenGL ES 渲染触发系统强杀，其余平台默认关闭。
  const PlayerVideoSurface({
    super.key,
    required this.controller,
    this.attachVideo = true,
    this.keepAwake = false,
    this.pauseUponEnteringBackground,
  });

  final PlayerController controller;

  /// 是否挂载 [Video]。全屏与小窗切换时必须互斥为 true。
  final bool attachVideo;

  /// 是否保持屏幕常亮；默认关闭，全屏移动端与 TV 场景显式开启。
  final bool keepAwake;

  /// 应用退后台时是否由 [Video] 自动暂停；为 null 时仅 iOS 默认开启。
  final bool? pauseUponEnteringBackground;

  /// 解析实际传给 [Video] 的后台暂停开关；调用方显式指定时优先采用。
  bool get effectivePauseUponEnteringBackground =>
      pauseUponEnteringBackground ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  @override
  State<PlayerVideoSurface> createState() => _PlayerVideoSurfaceState();
}

class _PlayerVideoSurfaceState extends State<PlayerVideoSurface> {
  bool _initialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(covariant PlayerVideoSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_sync);
    widget.controller.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    final initialized = widget.controller.initialized;
    final error = widget.controller.error;
    if (_initialized == initialized && _error == error) return;
    if (!mounted) return;
    setState(() {
      _initialized = initialized;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.controller.videoController;
    if (widget.attachVideo && _initialized && video != null) {
      return ColoredBox(
        color: Colors.black,
        child: Video(
          controller: video,
          controls: null,
          pauseUponEnteringBackgroundMode:
              widget.effectivePauseUponEnteringBackground,
          wakelock: widget.keepAwake,
        ),
      );
    }
    if (!widget.attachVideo) {
      return const ColoredBox(color: Colors.black);
    }
    return MediaArtwork(item: widget.controller.item, borderRadius: 0);
  }
}
