// Windows 桌面壳层桥接层，封装托盘常驻、主窗口显隐与原生独立小窗（PiP）通道通信。
// 主要与 PlayerSessionController 和应用根壳层协作；仅在 UI 主线程调用，
// 所有原生通道异常均在内部兜底，避免插件缺失或窗口句柄失效中断播放会话。
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 桌面独立小窗上报的用户交互动作类型。
enum DesktopPipActionType {
  togglePlay,
  seekBackward,
  seekForward,
  seekFraction,
  volumeDelta,
  toggleMute,
  expand,
  close,
}

/// 桌面独立小窗上报的一次交互事件；定位比例与音量增量通过 [value] 携带参数。
@immutable
class DesktopPipAction {
  /// 创建桌面独立小窗动作事件。
  const DesktopPipAction(this.type, {this.value});

  final DesktopPipActionType type;
  final double? value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DesktopPipAction && other.type == type && other.value == value;

  @override
  int get hashCode => Object.hash(type, value);

  @override
  String toString() => 'DesktopPipAction($type, value: $value)';
}

/// 推送给桌面托盘菜单与原生独立小窗控制层的播放状态快照。
@immutable
class DesktopPlaybackSnapshot {
  /// 创建播放状态快照；无活动会话时可将 [active] 置为 false。
  const DesktopPlaybackSnapshot({
    required this.active,
    this.playing = false,
    this.muted = false,
    this.detached = false,
    this.title = '',
    this.positionMs = 0,
    this.durationMs = 0,
    this.aspectRatio = 16 / 9,
  });

  /// 无活动播放会话时的空状态快照。
  static const DesktopPlaybackSnapshot inactive = DesktopPlaybackSnapshot(
    active: false,
  );

  final bool active;
  final bool playing;
  final bool muted;
  final bool detached;
  final String title;
  final int positionMs;
  final int durationMs;
  final double aspectRatio;

  /// 序列化为原生通道可编码的键值表。
  Map<String, Object?> toMap() => <String, Object?>{
    'active': active,
    'playing': playing,
    'muted': muted,
    'detached': detached,
    'title': title,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'aspectRatio': aspectRatio,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DesktopPlaybackSnapshot &&
          other.active == active &&
          other.playing == playing &&
          other.muted == muted &&
          other.detached == detached &&
          other.title == title &&
          other.positionMs == positionMs &&
          other.durationMs == durationMs &&
          other.aspectRatio == aspectRatio;

  @override
  int get hashCode => Object.hash(
    active,
    playing,
    muted,
    detached,
    title,
    positionMs,
    durationMs,
    aspectRatio,
  );
}

/// 桌面壳层能力抽象，隔离页面、会话控制器与底层 MethodChannel / Platform 依赖。
abstract class DesktopShellBridge {
  /// 创建桌面壳层桥接基类。
  const DesktopShellBridge();

  /// 当前运行环境是否支持原生桌面托盘与独立小窗能力。
  bool get isSupported;

  /// 用户点击主窗口关闭按钮（`shell.onCloseRequested`）时的回调。
  VoidCallback? get onCloseRequested;
  set onCloseRequested(VoidCallback? callback);

  /// 用户从托盘菜单请求彻底退出应用（`shell.onExitRequested`）时的回调。
  VoidCallback? get onExitRequested;
  set onExitRequested(VoidCallback? callback);

  /// 主窗口从托盘或后台被重新激活（`shell.onMainWindowActivated`）时的回调。
  VoidCallback? get onMainWindowActivated;
  set onMainWindowActivated(VoidCallback? callback);

  /// 原生独立小窗触发控制动作（`pip.onAction`）时的回调。
  ValueChanged<DesktopPipAction>? get onPipAction;
  set onPipAction(ValueChanged<DesktopPipAction>? callback);

  /// 配置主窗口关闭拦截行为与托盘提示文案；通道不可用时静默忽略。
  Future<void> configure({required bool hideToTrayOnClose, String? tooltip});

  /// 显示并激活主窗口；通道不可用时静默忽略。
  Future<void> showMainWindow();

  /// 将主窗口隐藏到系统托盘；通道不可用时静默忽略。
  Future<void> hideMainWindow();

  /// 查询主窗口当前是否可见；通道不可用或调用失败时默认返回 true。
  Future<bool> isMainWindowVisible();

  /// 通知原生宿主已完成退出前清理，可以销毁主窗口并结束进程。
  Future<void> confirmExit();

  /// 同步最新播放状态到原生托盘与独立小窗控制层；失败时静默忽略。
  Future<void> updatePlaybackState(DesktopPlaybackSnapshot snapshot);

  /// 创建或展示原生独立小窗并返回其视频承载窗口句柄（`HWND`）；
  /// 不支持或创建失败时返回 null，供调用方降级为应用内小窗。
  Future<int?> showPip({
    required double aspectRatio,
    required String title,
    required bool playing,
    required bool muted,
    required int positionMs,
    required int durationMs,
  });

  /// 隐藏原生独立小窗；通道不可用时静默忽略。
  Future<void> hidePip();

  /// 解除原生事件监听并清理回调引用。
  void dispose();
}

/// 基于 `MethodChannel('luma/desktop_shell')` 的 Windows 原生桌面壳层桥接实现。
class MethodChannelDesktopShellBridge extends DesktopShellBridge {
  /// 创建通道桥接；测试可注入自定义 [channel] 并显式覆盖 [isSupported]。
  MethodChannelDesktopShellBridge({
    MethodChannel channel = const MethodChannel(channelName),
    bool? isSupported,
  }) : _channel = channel,
       _isSupported =
           isSupported ??
           (!kIsWeb &&
               Platform.isWindows &&
               Platform.environment['FLUTTER_TEST'] != 'true') {
    if (_isSupported) {
      _channel.setMethodCallHandler(_handleMethodCall);
    }
  }

  /// 与 Windows runner 约定的桌面壳层通道名称。
  static const String channelName = 'luma/desktop_shell';

  final MethodChannel _channel;
  final bool _isSupported;
  bool _disposed = false;

  @override
  bool get isSupported => _isSupported;

  @override
  VoidCallback? onCloseRequested;

  @override
  VoidCallback? onExitRequested;

  @override
  VoidCallback? onMainWindowActivated;

  @override
  ValueChanged<DesktopPipAction>? onPipAction;

  @override
  Future<void> configure({
    required bool hideToTrayOnClose,
    String? tooltip,
  }) async {
    if (!_isSupported || _disposed) return;
    await _invokeSafely<void>('shell.configure', <String, Object?>{
      'hideToTrayOnClose': hideToTrayOnClose,
      'tooltip': ?tooltip,
    });
  }

  @override
  Future<void> showMainWindow() async {
    if (!_isSupported || _disposed) return;
    await _invokeSafely<void>('shell.showMainWindow');
  }

  @override
  Future<void> hideMainWindow() async {
    if (!_isSupported || _disposed) return;
    await _invokeSafely<void>('shell.hideMainWindow');
  }

  @override
  Future<bool> isMainWindowVisible() async {
    if (!_isSupported || _disposed) return true;
    final visible = await _invokeSafely<bool>('shell.isMainWindowVisible');
    return visible ?? true;
  }

  @override
  Future<void> confirmExit() async {
    if (!_isSupported || _disposed) return;
    await _invokeSafely<void>('shell.confirmExit');
  }

  @override
  Future<void> updatePlaybackState(DesktopPlaybackSnapshot snapshot) async {
    if (!_isSupported || _disposed) return;
    await _invokeSafely<void>('shell.updatePlaybackState', snapshot.toMap());
  }

  @override
  Future<int?> showPip({
    required double aspectRatio,
    required String title,
    required bool playing,
    required bool muted,
    required int positionMs,
    required int durationMs,
  }) async {
    if (!_isSupported || _disposed) return null;
    final result = await _invokeSafely<Object?>('pip.show', <String, Object?>{
      'aspectRatio': aspectRatio,
      'title': title,
      'playing': playing,
      'muted': muted,
      'positionMs': positionMs,
      'durationMs': durationMs,
    });
    if (result is int && result > 0) return result;
    return null;
  }

  @override
  Future<void> hidePip() async {
    if (!_isSupported || _disposed) return;
    await _invokeSafely<void>('pip.hide');
  }

  Future<T?> _invokeSafely<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<Object?> _handleMethodCall(MethodCall call) async {
    if (_disposed) return null;
    switch (call.method) {
      case 'shell.onCloseRequested':
        onCloseRequested?.call();
      case 'shell.onExitRequested':
        onExitRequested?.call();
      case 'shell.onMainWindowActivated':
        onMainWindowActivated?.call();
      case 'pip.onAction':
        final action = _parsePipAction(call.arguments);
        if (action != null) onPipAction?.call(action);
    }
    return null;
  }

  static DesktopPipAction? _parsePipAction(Object? arguments) {
    String? name;
    double? value;
    if (arguments is Map) {
      final rawAction = arguments['action'];
      if (rawAction is String) name = rawAction;
      final rawValue = arguments['value'];
      if (rawValue is num) value = rawValue.toDouble();
    } else if (arguments is String) {
      name = arguments;
    }
    final type = switch (name) {
      'togglePlay' => DesktopPipActionType.togglePlay,
      'seekBackward' => DesktopPipActionType.seekBackward,
      'seekForward' => DesktopPipActionType.seekForward,
      'seekFraction' => DesktopPipActionType.seekFraction,
      'volumeDelta' => DesktopPipActionType.volumeDelta,
      'toggleMute' => DesktopPipActionType.toggleMute,
      'expand' => DesktopPipActionType.expand,
      'close' => DesktopPipActionType.close,
      _ => null,
    };
    if (type == null) return null;
    return DesktopPipAction(type, value: value);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    onCloseRequested = null;
    onExitRequested = null;
    onMainWindowActivated = null;
    onPipAction = null;
    if (_isSupported) {
      _channel.setMethodCallHandler(null);
    }
  }
}

/// 不支持原生桌面壳层的平台或测试默认使用的空操作实现。
class NoOpDesktopShellBridge extends DesktopShellBridge {
  /// 创建空操作桌面壳层桥接。
  const NoOpDesktopShellBridge();

  @override
  bool get isSupported => false;

  @override
  VoidCallback? get onCloseRequested => null;
  @override
  set onCloseRequested(VoidCallback? callback) {}

  @override
  VoidCallback? get onExitRequested => null;
  @override
  set onExitRequested(VoidCallback? callback) {}

  @override
  VoidCallback? get onMainWindowActivated => null;
  @override
  set onMainWindowActivated(VoidCallback? callback) {}

  @override
  ValueChanged<DesktopPipAction>? get onPipAction => null;
  @override
  set onPipAction(ValueChanged<DesktopPipAction>? callback) {}

  @override
  Future<void> configure({
    required bool hideToTrayOnClose,
    String? tooltip,
  }) async {}

  @override
  Future<void> showMainWindow() async {}

  @override
  Future<void> hideMainWindow() async {}

  @override
  Future<bool> isMainWindowVisible() async => true;

  @override
  Future<void> confirmExit() async {}

  @override
  Future<void> updatePlaybackState(DesktopPlaybackSnapshot snapshot) async {}

  @override
  Future<int?> showPip({
    required double aspectRatio,
    required String title,
    required bool playing,
    required bool muted,
    required int positionMs,
    required int durationMs,
  }) async => null;

  @override
  Future<void> hidePip() async {}

  @override
  void dispose() {}
}
