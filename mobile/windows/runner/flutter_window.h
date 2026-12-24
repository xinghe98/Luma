#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>

#include "desktop_shell_plugin.h"
#include "win32_window.h"

// 承载 Flutter 视图与桌面原生壳层插件（托盘、关闭拦截、置顶视频小窗）的主窗口。
class FlutterWindow : public Win32Window {
 public:
  // 创建承载 |project| 对应 Flutter 视图的主窗口实例。
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // 待启动的 Flutter 工程配置。
  flutter::DartProject project_;

  // 主窗口承载的 Flutter 视图控制器。
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // 系统托盘、主窗口关闭拦截与桌面置顶小窗宿主插件。
  std::unique_ptr<DesktopShellPlugin> desktop_shell_plugin_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
