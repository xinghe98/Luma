// 随应用分发的原生第三方核心许可注册入口；与 XrayBridge 平台支持边界保持一致，重复调用幂等。
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/proxy/xray_bridge.dart';

bool _registered = false;

/// 将随应用分发的原生核心许可加入 Flutter 的开源许可目录。
///
/// 仅在内置 libXray 代理的平台（Android、Windows）注册对应许可；
/// iOS 等未分发代理二进制的平台直接跳过，且重复调用保持幂等。
void registerBundledLicenses() {
  if (!XrayBridge.isCurrentPlatformSupported || _registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'libXray',
    ], await rootBundle.loadString('assets/licenses/libXray-MIT.txt'));
    yield LicenseEntryWithLineBreaks(const [
      'Xray-core',
    ], await rootBundle.loadString('assets/licenses/Xray-core-MPL-2.0.txt'));
  });
}

/// 仅用于测试重置幂等标记，配合 [LicenseRegistry.reset] 验证各平台注册结果。
@visibleForTesting
void resetBundledLicensesForTesting() {
  _registered = false;
}
