// 内网 OTA 构建期参数解析与跨平台更新引擎工厂。
// 通过 `--dart-define=LUMA_LAN_UPDATE_URL=...` 与 `--dart-define=LUMA_BUILD_NUMBER=...` 注入，
// 未配置基址或非受支持平台时退化为 NoOpAppUpdatePort，不发起任何联网请求。
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../app/app_device_profile.dart';
import '../../app/app_metadata.g.dart';
import 'app_update_models.dart';
import 'lan_update_installer.dart';
import 'lan_updater.dart';

/// 应用运行期生效的版本元数据（支持打包推送时通过 dart-define 递增构建号）。
abstract final class AppUpdateRuntimeInfo {
  static const String lanUpdateBaseUrl = String.fromEnvironment(
    'LUMA_LAN_UPDATE_URL',
  );
  static const int buildNumber = int.fromEnvironment(
    'LUMA_BUILD_NUMBER',
    defaultValue: AppMetadata.buildNumber,
  );
  static const String versionName = String.fromEnvironment(
    'LUMA_VERSION_NAME',
    defaultValue: AppMetadata.version,
  );
}

/// 根据当前运行平台与设备形态推导 OTA 轨道；不支持的平台返回 null。
UpdatePlatformTrack? resolveUpdatePlatformTrack({
  required AppDeviceProfile deviceProfile,
  TargetPlatform? platform,
}) {
  if (kIsWeb) return null;
  final target = platform ?? defaultTargetPlatform;
  return switch (target) {
    TargetPlatform.android =>
      deviceProfile.isTelevision
          ? UpdatePlatformTrack.tv
          : UpdatePlatformTrack.android,
    TargetPlatform.windows => UpdatePlatformTrack.win,
    _ => null,
  };
}

/// 按构建期注入参数与运行平台构造内网更新端口；未配置时返回 [NoOpAppUpdatePort]。
AppUpdatePort createLanUpdater({
  required AppDeviceProfile deviceProfile,
  required AppUpdateInstaller installer,
  String baseUrl = AppUpdateRuntimeInfo.lanUpdateBaseUrl,
  int currentVersionCode = AppUpdateRuntimeInfo.buildNumber,
  String currentVersionName = AppUpdateRuntimeInfo.versionName,
  UpdateHttpClientFactory? httpClientFactory,
  TargetPlatform? platform,
}) {
  final normalized = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  if (normalized.isEmpty) return const NoOpAppUpdatePort();
  final track = resolveUpdatePlatformTrack(
    deviceProfile: deviceProfile,
    platform: platform,
  );
  if (track == null) return const NoOpAppUpdatePort();
  return LanUpdater(
    baseUrl: normalized,
    track: track,
    currentVersionCode: currentVersionCode,
    currentVersionName: currentVersionName,
    currentAppId: AppMetadata.androidApplicationId,
    installer: installer,
    httpClientFactory: httpClientFactory ?? HttpClient.new,
  );
}
