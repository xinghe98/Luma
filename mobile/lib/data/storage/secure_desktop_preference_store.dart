// 基于 FlutterSecureStorage 的桌面端窗口偏好持久化实现，协同 DesktopPreferenceStore
// 为 SettingsController 提供跨重启的关闭主窗口行为保存能力。
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'desktop_preference_store.dart';

/// 使用安全存储保存桌面端关闭主窗口行为；按 [DesktopCloseBehavior.name] 读写，未知值按 null 处理。
final class SecureDesktopPreferenceStore implements DesktopPreferenceStore {
  /// 创建基于 [FlutterSecureStorage] 的桌面窗口偏好存储。
  const SecureDesktopPreferenceStore(this._storage);

  static const _key = 'luma.desktop.close_behavior';
  final FlutterSecureStorage _storage;

  @override
  Future<DesktopCloseBehavior?> read() async {
    final value = await _storage.read(key: _key);
    for (final behavior in DesktopCloseBehavior.values) {
      if (behavior.name == value) return behavior;
    }
    return null;
  }

  @override
  Future<void> write(DesktopCloseBehavior behavior) =>
      _storage.write(key: _key, value: behavior.name);
}
