// Windows 桌面壳层插件声明（系统托盘、主窗口关闭拦截与独立置顶小窗桥接）。
// 由 FlutterWindow 在插件注册后创建并持有，通过 "luma/desktop_shell" MethodChannel
// 与 Dart 层通讯，并在主窗口顶层消息处理最前端接管 WM_CLOSE、系统注销会话及托盘事件。

#ifndef RUNNER_DESKTOP_SHELL_PLUGIN_H_
#define RUNNER_DESKTOP_SHELL_PLUGIN_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <cstdint>
#include <memory>
#include <optional>
#include <string>

#include "desktop_pip_window.h"

// 托管系统托盘、主窗口关闭/退出状态机与桌面置顶小窗的原生壳层组件。
class DesktopShellPlugin {
 public:
  // 在主线程绑定主窗口句柄与 Flutter BinaryMessenger，立即初始化 GDI+ 与系统托盘图标。
  DesktopShellPlugin(HWND main_hwnd, flutter::BinaryMessenger* messenger);
  ~DesktopShellPlugin();

  DesktopShellPlugin(const DesktopShellPlugin&) = delete;
  DesktopShellPlugin& operator=(const DesktopShellPlugin&) = delete;

  // 在 FlutterWindow::MessageHandler 最前端拦截关闭、注销会话、托盘回调与保底定时器。
  // 返回非空结果表示消息已由本组件消费，无需继续向后分发。
  std::optional<LRESULT> HandleWindowMessage(HWND hwnd,
                                             UINT message,
                                             WPARAM wparam,
                                             LPARAM lparam) noexcept;

  // 是否已进入强制退出阶段；为 true 时主窗口 WM_CLOSE 应直接进入销毁流程。
  bool force_quit() const noexcept { return force_quit_; }

  // 主动卸载通道回调、销毁小窗、移除托盘图标并关闭 GDI+（幂等）。
  void Shutdown();

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // 系统托盘生命周期与右键弹出菜单
  void AddOrUpdateTrayIcon(bool force_readd);
  void RemoveTrayIcon();
  std::wstring ComputeEffectiveTooltip() const;
  void ShowTrayContextMenu();

  // 主窗口显隐、激活与安全退出状态机
  void RestoreAndActivateMainWindow(bool notify_dart);
  void RequestAppExit();
  void TriggerForceQuit();

  void OnPipAction(const DesktopPipAction& event);
  void InvokeChannel(const std::string& method,
                     std::unique_ptr<flutter::EncodableValue> arguments);

  HWND main_hwnd_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<DesktopPipWindow> pip_window_;

  bool gdiplus_initialized_ = false;
  ULONG_PTR gdiplus_token_ = 0;

  UINT taskbar_created_message_ = 0;
  HICON app_icon_ = nullptr;
  bool tray_icon_added_ = false;
  std::wstring configured_tooltip_ = L"轻影 Luma";
  std::wstring last_applied_tooltip_;

  bool hide_to_tray_on_close_ = true;
  bool force_quit_ = false;
  bool exit_in_progress_ = false;
  bool session_ending_ = false;

  bool playback_active_ = false;
  bool playing_ = false;
  bool muted_ = false;
  bool detached_ = false;
  std::wstring playback_title_;
  int64_t position_ms_ = 0;
  int64_t duration_ms_ = 0;
  double aspect_ratio_ = 16.0 / 9.0;
};

#endif  // RUNNER_DESKTOP_SHELL_PLUGIN_H_
