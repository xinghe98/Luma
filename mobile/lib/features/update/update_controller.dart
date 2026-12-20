// 客户端内网 OTA 更新状态控制器：
// 负责启动静默检测、设置页/关于弹层手动检查、单飞流式下载、
// Android 未知来源授权衔接与回前台续装，以及 Windows 启动安装器后的平滑退出。
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/update/app_update_models.dart';
import '../../data/update/lan_update_installer.dart';

/// 应用内更新界面的不可变状态快照。
@immutable
final class UpdateUiState {
  /// 构造更新状态快照。
  const UpdateUiState({
    this.enabled = false,
    this.track,
    this.isChecking = false,
    this.available,
    this.dialogVisible = false,
    this.isDownloading = false,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.pendingInstallPath,
    this.needsInstallPermission = false,
    this.errorReason,
  });

  final bool enabled;
  final UpdatePlatformTrack? track;
  final bool isChecking;
  final AppUpdateRelease? available;
  final bool dialogVisible;
  final bool isDownloading;
  final int downloadedBytes;
  final int totalBytes;
  final String? pendingInstallPath;
  final bool needsInstallPermission;
  final UpdateErrorReason? errorReason;

  /// 复制并按需替换字段；可空字段通过显式标志清零。
  UpdateUiState copyWith({
    bool? enabled,
    UpdatePlatformTrack? track,
    bool? isChecking,
    AppUpdateRelease? available,
    bool clearAvailable = false,
    bool? dialogVisible,
    bool? isDownloading,
    int? downloadedBytes,
    int? totalBytes,
    String? pendingInstallPath,
    bool clearPendingInstallPath = false,
    bool? needsInstallPermission,
    UpdateErrorReason? errorReason,
    bool clearErrorReason = false,
  }) {
    return UpdateUiState(
      enabled: enabled ?? this.enabled,
      track: track ?? this.track,
      isChecking: isChecking ?? this.isChecking,
      available: clearAvailable ? null : (available ?? this.available),
      dialogVisible: dialogVisible ?? this.dialogVisible,
      isDownloading: isDownloading ?? this.isDownloading,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      pendingInstallPath: clearPendingInstallPath
          ? null
          : (pendingInstallPath ?? this.pendingInstallPath),
      needsInstallPermission:
          needsInstallPermission ?? this.needsInstallPermission,
      errorReason: clearErrorReason ? null : (errorReason ?? this.errorReason),
    );
  }
}

/// 应用内 OTA 更新状态编排器。
///
/// 持有 [AppUpdatePort] 与 [AppUpdateInstaller]，对外发布 [UpdateUiState]；
/// 未启用时所有检查和下载操作均为安全空操作。
class UpdateController extends ChangeNotifier {
  /// 创建更新控制器。
  UpdateController({
    required AppUpdatePort updater,
    required AppUpdateInstaller installer,
    this.onRequestAppExit,
  }) : _updater = updater,
       _installer = installer,
       _state = UpdateUiState(enabled: updater.isEnabled, track: updater.track);

  /// Windows 拉起 NSIS 安装包成功后由宿主注入的平滑退出回调。
  Future<void> Function()? onRequestAppExit;

  final AppUpdatePort _updater;
  final AppUpdateInstaller _installer;

  UpdateUiState _state;
  String? _pendingNotice;
  bool _startedSilentCheck = false;
  int? _dismissedVersionCode;
  int _checkSeq = 0;
  int _downloadSeq = 0;
  StreamSubscription<UpdateDownloadEvent>? _downloadSub;
  bool _sheetPresented = false;
  bool _disposed = false;

  /// 当前更新状态快照。
  UpdateUiState get state => _state;

  /// 是否已启用内网更新能力。
  bool get isEnabled => _state.enabled;

  /// 平台在拉起安装器后是否会自动退出旧进程（Windows 为 true）。
  bool get exitsAppAfterInstallLaunch => _installer.exitsAppAfterInstallLaunch;

  /// 认领当前更新弹层的展示权，防止宿主与页面重复弹出两层。
  bool claimSheetPresentation() {
    if (_sheetPresented) return false;
    _sheetPresented = true;
    return true;
  }

  /// 释放更新弹层的展示权；在弹层关闭回调中调用。
  void releaseSheetPresentation() {
    _sheetPresented = false;
  }

  /// 读取并清空待展示的一次性轻提示文案（如“当前已是最新版本”）。
  String? consumeNotice() {
    final value = _pendingNotice;
    _pendingNotice = null;
    return value;
  }

  /// 启动后的静默检查与过期缓存清理；每个应用会话仅执行一次，失败或已是最新不打扰用户。
  void checkSilentlyOnStart() {
    if (_disposed || !_updater.isEnabled || _startedSilentCheck) return;
    _startedSilentCheck = true;
    unawaited(_updater.sweepStalePackages());
    unawaited(_runCheck(manual: false));
  }

  /// 手动检查更新（由设置页或关于弹层触发）；清除本次会话的忽略记录并反馈结果。
  Future<void> checkManually() async {
    if (_disposed || !_updater.isEnabled) return;
    await _runCheck(manual: true);
  }

  Future<void> _runCheck({required bool manual}) async {
    if (_state.isDownloading) {
      if (manual) {
        _setState(_state.copyWith(dialogVisible: true));
      }
      return;
    }
    final seq = ++_checkSeq;
    if (manual) {
      _dismissedVersionCode = null;
      _setState(_state.copyWith(isChecking: true));
    }

    UpdateCheckResult result;
    try {
      result = await _updater.checkForUpdate();
    } on Object {
      result = const UpdateCheckFailed(UpdateErrorReason.networkUnreachable);
    }
    if (_disposed || seq != _checkSeq) return;

    switch (result) {
      case UpdateAvailable(:final release):
        final suppressed =
            !manual && release.versionCode == _dismissedVersionCode;
        if (suppressed) {
          _setState(_state.copyWith(isChecking: false));
        } else {
          final changed = _state.available?.versionCode != release.versionCode;
          _setState(
            _state.copyWith(
              isChecking: false,
              available: release,
              dialogVisible: true,
              clearErrorReason: true,
              downloadedBytes: changed ? 0 : _state.downloadedBytes,
              totalBytes: changed ? 0 : _state.totalBytes,
              clearPendingInstallPath: changed,
              needsInstallPermission: changed
                  ? false
                  : _state.needsInstallPermission,
            ),
          );
        }
      case UpdateUpToDate():
        _setState(_state.copyWith(isChecking: false));
        if (manual) {
          _pendingNotice = '当前已是最新版本';
          _notifySafe();
        }
      case UpdateDisabled():
        if (manual) {
          _setState(_state.copyWith(isChecking: false));
        }
      case UpdateCheckFailed(:final reason):
        _setState(_state.copyWith(isChecking: false));
        if (manual) {
          _pendingNotice = reason.userMessage;
          _notifySafe();
        }
    }
  }

  /// 开始单飞下载当前可用版本安装包；校验通过后衔接权限校验与系统安装器。
  Future<void> startDownload() async {
    if (_disposed || !_updater.isEnabled || _downloadSub != null) return;
    final release = _state.available;
    if (release == null) return;

    final seq = ++_downloadSeq;
    _setState(
      _state.copyWith(
        dialogVisible: true,
        isDownloading: true,
        downloadedBytes: 0,
        totalBytes: release.sizeBytes > 0 ? release.sizeBytes : 0,
        clearPendingInstallPath: true,
        needsInstallPermission: false,
        clearErrorReason: true,
      ),
    );

    var terminated = false;
    _downloadSub = _updater
        .downloadUpdate(release)
        .listen(
          (event) {
            if (_disposed || seq != _downloadSeq) return;
            switch (event) {
              case UpdateDownloadProgress(
                :final downloadedBytes,
                :final totalBytes,
              ):
                _setState(
                  _state.copyWith(
                    isDownloading: true,
                    clearErrorReason: true,
                    downloadedBytes: downloadedBytes < 0 ? 0 : downloadedBytes,
                    totalBytes: totalBytes < 0 ? 0 : totalBytes,
                  ),
                );
              case UpdateDownloadReady(:final filePath, :final release):
                terminated = true;
                final finishedBytes = _state.totalBytes > 0
                    ? _state.totalBytes
                    : (release.sizeBytes > _state.downloadedBytes
                          ? release.sizeBytes
                          : _state.downloadedBytes);
                _setState(
                  _state.copyWith(
                    isDownloading: false,
                    pendingInstallPath: filePath,
                    needsInstallPermission: false,
                    clearErrorReason: true,
                    downloadedBytes: finishedBytes,
                  ),
                );
                unawaited(_proceedToInstall(filePath, seq: seq));
              case UpdateDownloadFailed(:final reason):
                terminated = true;
                _setState(
                  _state.copyWith(isDownloading: false, errorReason: reason),
                );
            }
          },
          onError: (_) {
            if (_disposed || seq != _downloadSeq) return;
            terminated = true;
            _setState(
              _state.copyWith(
                isDownloading: false,
                errorReason: UpdateErrorReason.networkUnreachable,
              ),
            );
          },
          onDone: () {
            if (seq != _downloadSeq) return;
            _downloadSub = null;
            if (!_disposed && !terminated) {
              _setState(
                _state.copyWith(
                  isDownloading: false,
                  errorReason: UpdateErrorReason.networkUnreachable,
                ),
              );
            }
          },
          cancelOnError: true,
        );
  }

  Future<void> _proceedToInstall(String filePath, {required int seq}) async {
    final canInstall = await _installer.canRequestPackageInstalls();
    if (_disposed || seq != _downloadSeq) return;
    if (!canInstall) {
      _setState(
        _state.copyWith(
          needsInstallPermission: true,
          dialogVisible: true,
          clearErrorReason: true,
        ),
      );
      return;
    }

    final launched = await _installer.launchInstaller(filePath);
    if (_disposed || seq != _downloadSeq) return;
    if (!launched) {
      _setState(
        _state.copyWith(
          isDownloading: false,
          needsInstallPermission: false,
          errorReason: UpdateErrorReason.installerLaunchFailed,
          dialogVisible: true,
        ),
      );
      return;
    }

    if (_installer.exitsAppAfterInstallLaunch) {
      await onRequestAppExit?.call();
    }
  }

  /// 取消当前下载并关闭更新弹层，底层流会同步清理 `.part` 临时文件。
  Future<void> cancelDownload() async {
    ++_downloadSeq;
    final sub = _downloadSub;
    _downloadSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    if (_disposed) return;
    _setState(
      _state.copyWith(
        isDownloading: false,
        downloadedBytes: 0,
        totalBytes: 0,
        dialogVisible: false,
        clearErrorReason: true,
        needsInstallPermission: false,
      ),
    );
  }

  /// 用户关闭或“稍后再说”；非下载且非待授权状态下会记录本会话已忽略的版本号。
  void dismissDialog() {
    if (!_state.isDownloading && !_state.needsInstallPermission) {
      _dismissedVersionCode = _state.available?.versionCode;
    }
    unawaited(cancelDownload());
  }

  /// 打开 Android「安装未知应用」系统设置页。
  Future<void> openUnknownSourcesSettings() async {
    if (_disposed) return;
    await _installer.openUnknownSourcesSettings();
  }

  /// 应用切回前台时检查授权：若此前因缺少未知来源权限暂缓安装且现已授权，立即续拉系统安装器。
  Future<void> onAppResumed() async {
    if (_disposed) return;
    final pendingPath = _state.pendingInstallPath;
    if (pendingPath == null || !_state.needsInstallPermission) return;
    final canInstall = await _installer.canRequestPackageInstalls();
    if (_disposed || !canInstall) return;
    if (_state.pendingInstallPath != pendingPath ||
        !_state.needsInstallPermission) {
      return;
    }
    _setState(
      _state.copyWith(needsInstallPermission: false, clearErrorReason: true),
    );
    final launched = await _installer.launchInstaller(pendingPath);
    if (_disposed) return;
    if (!launched) {
      _setState(
        _state.copyWith(
          errorReason: UpdateErrorReason.installerLaunchFailed,
          dialogVisible: true,
        ),
      );
    }
  }

  void _setState(UpdateUiState next) {
    _state = next;
    _notifySafe();
  }

  void _notifySafe() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_checkSeq;
    ++_downloadSeq;
    final sub = _downloadSub;
    _downloadSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    super.dispose();
  }
}
