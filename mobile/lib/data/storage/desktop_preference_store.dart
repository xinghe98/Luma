// 桌面端窗口行为偏好抽象与持久化契约，供 SettingsController 与桌面窗口宿主共享；
// 读写失败不阻塞应用启动或运行期切换。

/// 桌面端点击主窗口关闭按钮时的处理方式。
enum DesktopCloseBehavior {
  /// 隐藏主窗口到系统托盘，正在播放的视频以独立桌面小窗继续保留。
  hideToTray,

  /// 保存播放进度后直接退出整个应用。
  exitApp,
}

/// 桌面端关闭窗口偏好持久化接口；读写失败不阻塞启动或切换。
abstract interface class DesktopPreferenceStore {
  /// 读取保存的桌面主窗口关闭行为；未保存、值未知或读取失败时返回 null。
  Future<DesktopCloseBehavior?> read();

  /// 持久化桌面主窗口关闭行为选择。
  Future<void> write(DesktopCloseBehavior behavior);
}
