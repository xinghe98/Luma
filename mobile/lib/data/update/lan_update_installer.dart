// 跨平台安装包缓存目录定位、授权检查与系统安装器拉起桥接。
// Android 通过 MethodChannel 调用 MainActivity + FileProvider；
// Windows 通过 Win32 ShellExecuteW 拉起需要 UAC 提权的 NSIS 安装包，不引入额外插件。
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef _ShellExecuteWNative =
    IntPtr Function(
      IntPtr hwnd,
      Pointer<Utf16> lpOperation,
      Pointer<Utf16> lpFile,
      Pointer<Utf16> lpParameters,
      Pointer<Utf16> lpDirectory,
      Int32 nShowCmd,
    );
typedef _ShellExecuteWDart =
    int Function(
      int hwnd,
      Pointer<Utf16> lpOperation,
      Pointer<Utf16> lpFile,
      Pointer<Utf16> lpParameters,
      Pointer<Utf16> lpDirectory,
      int nShowCmd,
    );

/// 平台安装包落盘与安装器拉起接口，测试可注入无原生依赖的桩实现。
abstract interface class AppUpdateInstaller {
  /// 拉起安装器成功后是否应主动退出当前客户端进程（Windows 覆盖 `$INSTDIR` 需要先释放 DLL）。
  bool get exitsAppAfterInstallLaunch;

  /// 解析当前平台存放更新安装包的私有缓存目录；不支持或失败返回 null。
  Future<Directory?> resolveUpdateCacheDir();

  /// 当前是否允许应用拉起未知来源安装包（Android 8+ 需单独授权，Windows 恒为 true）。
  Future<bool> canRequestPackageInstalls();

  /// 打开系统「安装未知应用」授权页；不支持的平台静默跳过。
  Future<void> openUnknownSourcesSettings();

  /// 拉起系统安装程序执行覆盖安装，成功发起返回 true。
  Future<bool> launchInstaller(String filePath);
}

/// 生产环境平台安装桥：按运行操作系统分发到 Android MethodChannel 或 Windows ShellExecuteW。
final class PlatformAppUpdateInstaller implements AppUpdateInstaller {
  /// 创建默认平台安装桥。
  const PlatformAppUpdateInstaller();

  static const _channel = MethodChannel('com.luma.luma/app_update');
  static const _windowsCacheSubdir = 'luma_lan_updates';
  static const _swShowNormal = 1;

  @override
  bool get exitsAppAfterInstallLaunch => !kIsWeb && Platform.isWindows;

  @override
  Future<Directory?> resolveUpdateCacheDir() async {
    if (kIsWeb) return null;
    if (Platform.isAndroid) {
      try {
        final path = await _channel.invokeMethod<String>('getCacheDir');
        if (path == null || path.trim().isEmpty) return null;
        return Directory(path);
      } on Object {
        return null;
      }
    }
    if (Platform.isWindows) {
      final base = Directory.systemTemp;
      return Directory(
        '${base.path}${Platform.pathSeparator}$_windowsCacheSubdir',
      );
    }
    return null;
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ??
            false;
      } on Object {
        return false;
      }
    }
    return Platform.isWindows;
  }

  @override
  Future<void> openUnknownSourcesSettings() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openUnknownSourcesSettings');
    } on Object {
      // 部分电视或精简 ROM 不支持该设置入口时静默忽略。
    }
  }

  @override
  Future<bool> launchInstaller(String filePath) async {
    if (kIsWeb || filePath.trim().isEmpty) return false;
    if (Platform.isAndroid) {
      try {
        return await _channel.invokeMethod<bool>('installApk', <String, Object>{
              'path': filePath,
            }) ??
            false;
      } on Object {
        return false;
      }
    }
    if (Platform.isWindows) {
      return _launchWindowsSetup(filePath);
    }
    return false;
  }

  /// 调用 ShellExecuteW("open", filePath) 触发 Windows UAC 提权并启动 NSIS 安装程序。
  static bool _launchWindowsSetup(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) return false;
    final shell32 = DynamicLibrary.open('shell32.dll');
    final shellExecuteW = shell32
        .lookupFunction<_ShellExecuteWNative, _ShellExecuteWDart>(
          'ShellExecuteW',
        );
    final verb = 'open'.toNativeUtf16(allocator: calloc);
    final target = file.absolute.path.toNativeUtf16(allocator: calloc);
    final workDir = file.parent.absolute.path.toNativeUtf16(allocator: calloc);
    try {
      final result = shellExecuteW(
        0,
        verb,
        target,
        nullptr,
        workDir,
        _swShowNormal,
      );
      // Win32 约定：ShellExecuteW 返回值大于 32 表示调用成功。
      return result > 32;
    } on Object {
      return false;
    } finally {
      calloc.free(verb);
      calloc.free(target);
      calloc.free(workDir);
    }
  }
}

/// 空安装桥：用于无 OTA 环境与默认测试容器。
final class NoOpAppUpdateInstaller implements AppUpdateInstaller {
  const NoOpAppUpdateInstaller();

  @override
  bool get exitsAppAfterInstallLaunch => false;

  @override
  Future<Directory?> resolveUpdateCacheDir() async => null;

  @override
  Future<bool> canRequestPackageInstalls() async => false;

  @override
  Future<void> openUnknownSourcesSettings() async {}

  @override
  Future<bool> launchInstaller(String filePath) async => false;
}
