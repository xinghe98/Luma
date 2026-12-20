// 应用内网 OTA 更新领域模型与端口契约。
// 覆盖 Android 手机、Android TV 与 Windows x64 三条分发轨道，
// 由 LanUpdater、LanUpdateParser 与 UpdateController 共享，不依赖 UI 层。

/// 客户端内网 OTA 分发轨道，对应静态更新站 `/luma/<track>/` 子路径。
enum UpdatePlatformTrack {
  /// Android 手机/平板（arm64-v8a APK）。
  android('android', '.apk', 'Android 手机'),

  /// Android TV / 电视盒子（armeabi-v7a + arm64-v8a APK）。
  tv('tv', '.apk', 'Android TV'),

  /// Windows 10/11 x64（NSIS 安装包）。
  win('win', '.exe', 'Windows x64');

  const UpdatePlatformTrack(
    this.pathSegment,
    this.expectedExtension,
    this.displayName,
  );

  /// 静态站点中该轨道的子目录名及 version.json 中的 platform 字段值。
  final String pathSegment;

  /// 该轨道合法安装包的文件扩展名（小写，含点号）。
  final String expectedExtension;

  /// 用于界面的中文平台名称。
  final String displayName;

  /// 按 platform 字符串查找轨道；未匹配返回 null。
  static UpdatePlatformTrack? fromSegment(String value) {
    final normalized = value.trim().toLowerCase();
    for (final track in values) {
      if (track.pathSegment == normalized) return track;
    }
    return null;
  }
}

/// 远端可安装新版本的元数据，与内网站点 `<track>/version.json` 契约对齐。
final class AppUpdateRelease {
  /// 构造远端版本元数据。
  const AppUpdateRelease({
    required this.versionName,
    required this.versionCode,
    required this.appId,
    required this.platform,
    required this.downloadUrl,
    required this.fileName,
    required this.sizeBytes,
    required this.sha256,
    required this.note,
    required this.builtAt,
  });

  final String versionName;
  final int versionCode;
  final String appId;
  final UpdatePlatformTrack platform;
  final String downloadUrl;
  final String fileName;
  final int sizeBytes;
  final String sha256;
  final String note;
  final String builtAt;

  @override
  bool operator ==(Object other) =>
      other is AppUpdateRelease &&
      other.versionName == versionName &&
      other.versionCode == versionCode &&
      other.appId == appId &&
      other.platform == platform &&
      other.downloadUrl == downloadUrl &&
      other.fileName == fileName &&
      other.sizeBytes == sizeBytes &&
      other.sha256 == sha256 &&
      other.note == note &&
      other.builtAt == builtAt;

  @override
  int get hashCode => Object.hash(
    versionName,
    versionCode,
    appId,
    platform,
    downloadUrl,
    fileName,
    sizeBytes,
    sha256,
    note,
    builtAt,
  );
}

/// 更新检查、下载或拉起安装时的失败原因分类。
enum UpdateErrorReason {
  networkUnreachable,
  invalidManifest,
  hostMismatch,
  integrityMismatch,
  storageError,
  installerLaunchFailed;

  /// 返回面向用户的简洁中文提示文案，供轻提示与更新弹层共用。
  String get userMessage => switch (this) {
    UpdateErrorReason.networkUnreachable => '无法连接内网更新服务，请确认已接入家庭网络后重试',
    UpdateErrorReason.invalidManifest => '更新清单格式异常，请稍后重试',
    UpdateErrorReason.hostMismatch => '更新包下载地址与受信任内网源不一致，已中止',
    UpdateErrorReason.integrityMismatch => '安装包完整性校验失败，请重新下载',
    UpdateErrorReason.storageError => '写入本地缓存失败，请检查设备剩余空间',
    UpdateErrorReason.installerLaunchFailed => '未能拉起系统安装程序，请稍后重试',
  };
}

/// 检查更新的结果。
sealed class UpdateCheckResult {
  const UpdateCheckResult();
}

/// 发现可安装的较新版本。
final class UpdateAvailable extends UpdateCheckResult {
  const UpdateAvailable(this.release);
  final AppUpdateRelease release;
}

/// 当前已是最新（或高于远端）版本。
final class UpdateUpToDate extends UpdateCheckResult {
  const UpdateUpToDate();
}

/// 未配置内网更新源或当前平台不支持应用内 OTA。
final class UpdateDisabled extends UpdateCheckResult {
  const UpdateDisabled();
}

/// 检查更新失败。
final class UpdateCheckFailed extends UpdateCheckResult {
  const UpdateCheckFailed(this.reason);
  final UpdateErrorReason reason;
}

/// 更新包下载流事件。
sealed class UpdateDownloadEvent {
  const UpdateDownloadEvent();
}

/// 下载进度更新；[totalBytes] 为 -1 时表示服务端未提供总长度。
final class UpdateDownloadProgress extends UpdateDownloadEvent {
  const UpdateDownloadProgress({
    required this.downloadedBytes,
    required this.totalBytes,
  });

  final int downloadedBytes;
  final int totalBytes;
}

/// 下载并通过 SHA-256 校验，[filePath] 指向本地待安装文件。
final class UpdateDownloadReady extends UpdateDownloadEvent {
  const UpdateDownloadReady({required this.filePath, required this.release});

  final String filePath;
  final AppUpdateRelease release;
}

/// 下载或校验失败。
final class UpdateDownloadFailed extends UpdateDownloadEvent {
  const UpdateDownloadFailed(this.reason);

  final UpdateErrorReason reason;
}

/// 应用内更新引擎端口契约。
///
/// 未配置 `LUMA_LAN_UPDATE_URL` 或非受支持平台注入 [NoOpAppUpdatePort]；
/// 配置后注入 `LanUpdater`，仅与构建期锁定的内网源通信并强制校验 SHA-256。
abstract interface class AppUpdatePort {
  /// 当前构建是否启用了内网自更新能力。
  bool get isEnabled;

  /// 当前客户端对应的分发轨道；未启用时为 null。
  UpdatePlatformTrack? get track;

  /// 拉取并校验当前轨道的 `version.json`。
  Future<UpdateCheckResult> checkForUpdate();

  /// 流式下载并校验指定版本安装包；取消订阅时会中止下载并清理 `.part` 临时文件。
  Stream<UpdateDownloadEvent> downloadUpdate(AppUpdateRelease release);

  /// 清理过期缓存与残留 `.part` 文件；失败时静默忽略。
  Future<void> sweepStalePackages();
}

/// 空实现：未配置内网更新源或测试默认装配时使用，不产生任何网络或磁盘访问。
final class NoOpAppUpdatePort implements AppUpdatePort {
  const NoOpAppUpdatePort();

  @override
  bool get isEnabled => false;

  @override
  UpdatePlatformTrack? get track => null;

  @override
  Future<UpdateCheckResult> checkForUpdate() async => const UpdateDisabled();

  @override
  Stream<UpdateDownloadEvent> downloadUpdate(AppUpdateRelease release) =>
      const Stream<UpdateDownloadEvent>.empty();

  @override
  Future<void> sweepStalePackages() async {}
}
