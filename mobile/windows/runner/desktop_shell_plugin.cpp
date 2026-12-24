// Windows 桌面壳层插件实现。
// 负责在主窗口生命周期内维护 Shell_NotifyIconW 系统托盘、Explorer 重启重连、
// 主窗口关闭隐藏/安全退出双定时器兜底（1.5s 隐藏兜底、2.5s 强退保底）以及
// DesktopPipWindow 小窗的 MethodChannel（"luma/desktop_shell"）双向通信。

#include "desktop_shell_plugin.h"

#include <flutter/standard_method_codec.h>
#include <objidl.h>
#include <shellapi.h>

#include <algorithm>
#include <cstring>

using std::max;
using std::min;
#include <gdiplus.h>

#include "resource.h"

namespace {

constexpr char kChannelName[] = "luma/desktop_shell";
constexpr wchar_t kDefaultTooltip[] = L"轻影 Luma";

constexpr UINT kTrayCallbackMessage = WM_APP + 0x41;
constexpr UINT kTrayIconId = 1;

constexpr UINT_PTR kCloseHideFallbackTimerId = 0x4C554D01;
constexpr UINT_PTR kExitFailsafeTimerId = 0x4C554D02;
constexpr UINT kCloseHideFallbackMs = 1500;
constexpr UINT kExitFailsafeMs = 2500;

enum TrayMenuCommand : UINT {
  kCmdShowMainWindow = 1001,
  kCmdTogglePlayback = 1002,
  kCmdExpandToMain = 1003,
  kCmdClosePip = 1004,
  kCmdExitApp = 1005,
};

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int required = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (required <= 0) {
    return std::wstring();
  }
  std::wstring wide(static_cast<size_t>(required), L'\0');
  const int converted = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), wide.data(),
      required);
  if (converted <= 0) {
    return std::wstring();
  }
  return wide;
}

// 安全截断并写入 NOTIFYICONDATAW::szTip（上限 127 字符 + 结尾 NUL），避免切断代理对。
void CopyTrayTooltipSafe(wchar_t (&dest)[128], const std::wstring& tooltip) {
  std::memset(dest, 0, sizeof(dest));
  size_t len = std::min<size_t>(tooltip.size(), 127u);
  if (len > 0 && len < tooltip.size() && tooltip[len - 1] >= 0xD800 &&
      tooltip[len - 1] <= 0xDBFF) {
    --len;
  }
  if (len > 0) {
    std::memcpy(dest, tooltip.data(), len * sizeof(wchar_t));
  }
  dest[len] = L'\0';
}

const flutter::EncodableMap* TryGetMap(const flutter::EncodableValue* value) {
  if (!value) {
    return nullptr;
  }
  return std::get_if<flutter::EncodableMap>(value);
}

std::optional<bool> FindBool(const flutter::EncodableMap* map,
                             const char* key) {
  if (!map) {
    return std::nullopt;
  }
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return std::nullopt;
  }
  if (const auto* b = std::get_if<bool>(&it->second)) {
    return *b;
  }
  return std::nullopt;
}

std::optional<std::string> FindString(const flutter::EncodableMap* map,
                                      const char* key) {
  if (!map) {
    return std::nullopt;
  }
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return std::nullopt;
  }
  if (const auto* s = std::get_if<std::string>(&it->second)) {
    return *s;
  }
  return std::nullopt;
}

std::optional<int64_t> FindInt64(const flutter::EncodableMap* map,
                                 const char* key) {
  if (!map) {
    return std::nullopt;
  }
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return std::nullopt;
  }
  if (auto v = it->second.TryGetLongValue()) {
    return *v;
  }
  if (const auto* d = std::get_if<double>(&it->second)) {
    return static_cast<int64_t>(*d);
  }
  return std::nullopt;
}

std::optional<double> FindDouble(const flutter::EncodableMap* map,
                                 const char* key) {
  if (!map) {
    return std::nullopt;
  }
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) {
    return std::nullopt;
  }
  if (const auto* d = std::get_if<double>(&it->second)) {
    return *d;
  }
  if (auto v = it->second.TryGetLongValue()) {
    return static_cast<double>(*v);
  }
  return std::nullopt;
}

}  // namespace

DesktopShellPlugin::DesktopShellPlugin(HWND main_hwnd,
                                       flutter::BinaryMessenger* messenger)
    : main_hwnd_(main_hwnd) {
  Gdiplus::GdiplusStartupInput startup_input;
  if (Gdiplus::GdiplusStartup(&gdiplus_token_, &startup_input, nullptr) ==
      Gdiplus::Ok) {
    gdiplus_initialized_ = true;
  }

  taskbar_created_message_ = ::RegisterWindowMessageW(L"TaskbarCreated");
  app_icon_ = ::LoadIconW(::GetModuleHandleW(nullptr),
                          MAKEINTRESOURCEW(IDI_APP_ICON));

  pip_window_ = std::make_unique<DesktopPipWindow>(
      main_hwnd_, [this](const DesktopPipAction& event) { OnPipAction(event); });

  if (messenger) {
    channel_ =
        std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            messenger, kChannelName,
            &flutter::StandardMethodCodec::GetInstance());
    channel_->SetMethodCallHandler(
        [this](const auto& call, auto result) {
          HandleMethodCall(call, std::move(result));
        });
  }

  AddOrUpdateTrayIcon(true);
}

DesktopShellPlugin::~DesktopShellPlugin() {
  Shutdown();
}

void DesktopShellPlugin::Shutdown() {
  if (main_hwnd_ && ::IsWindow(main_hwnd_)) {
    ::KillTimer(main_hwnd_, kCloseHideFallbackTimerId);
    ::KillTimer(main_hwnd_, kExitFailsafeTimerId);
  }

  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
    channel_.reset();
  }

  if (pip_window_) {
    pip_window_->Shutdown();
    pip_window_.reset();
  }

  RemoveTrayIcon();

  if (gdiplus_initialized_) {
    Gdiplus::GdiplusShutdown(gdiplus_token_);
    gdiplus_initialized_ = false;
    gdiplus_token_ = 0;
  }
}

std::optional<LRESULT> DesktopShellPlugin::HandleWindowMessage(
    HWND hwnd,
    UINT message,
    WPARAM wparam,
    LPARAM lparam) noexcept {
  if (hwnd != main_hwnd_) {
    return std::nullopt;
  }

  if (taskbar_created_message_ != 0 && message == taskbar_created_message_) {
    tray_icon_added_ = false;
    last_applied_tooltip_.clear();
    AddOrUpdateTrayIcon(true);
    return 0;
  }

  switch (message) {
    case kTrayCallbackMessage: {
      const UINT mouse_msg = LOWORD(lparam);
      if (mouse_msg == WM_LBUTTONUP || mouse_msg == WM_LBUTTONDBLCLK) {
        RestoreAndActivateMainWindow(true);
      } else if (mouse_msg == WM_RBUTTONUP || mouse_msg == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
      }
      return 0;
    }

    case WM_QUERYENDSESSION:
      return TRUE;

    case WM_ENDSESSION:
      if (wparam == TRUE) {
        session_ending_ = true;
        RequestAppExit();
      }
      return 0;

    case WM_CLOSE:
      if (force_quit_) {
        if (pip_window_) {
          pip_window_->Shutdown();
        }
        RemoveTrayIcon();
        return std::nullopt;
      }

      if (hide_to_tray_on_close_ && !session_ending_ && !exit_in_progress_) {
        InvokeChannel("shell.onCloseRequested", nullptr);
        ::SetTimer(main_hwnd_, kCloseHideFallbackTimerId, kCloseHideFallbackMs,
                   nullptr);
        return 0;
      }

      RequestAppExit();
      return 0;

    case WM_TIMER: {
      const auto timer_id = static_cast<UINT_PTR>(wparam);
      if (timer_id == kCloseHideFallbackTimerId) {
        ::KillTimer(main_hwnd_, kCloseHideFallbackTimerId);
        if (!exit_in_progress_ && !force_quit_ && ::IsWindow(main_hwnd_) &&
            ::IsWindowVisible(main_hwnd_)) {
          ::ShowWindow(main_hwnd_, SW_HIDE);
        }
        return 0;
      }
      if (timer_id == kExitFailsafeTimerId) {
        ::KillTimer(main_hwnd_, kExitFailsafeTimerId);
        TriggerForceQuit();
        return 0;
      }
      break;
    }
  }

  return std::nullopt;
}

void DesktopShellPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const flutter::EncodableMap* args = TryGetMap(call.arguments());

  if (method == "shell.configure") {
    if (auto hide = FindBool(args, "hideToTrayOnClose")) {
      hide_to_tray_on_close_ = *hide;
    }
    if (auto tip = FindString(args, "tooltip")) {
      std::wstring wide_tip = Utf16FromUtf8(*tip);
      if (wide_tip.size() > 127u) {
        wide_tip.resize(127u);
      }
      configured_tooltip_ =
          wide_tip.empty() ? std::wstring(kDefaultTooltip) : wide_tip;
    }
    AddOrUpdateTrayIcon(false);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "shell.showMainWindow") {
    RestoreAndActivateMainWindow(false);
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "shell.hideMainWindow") {
    if (main_hwnd_ && ::IsWindow(main_hwnd_)) {
      ::KillTimer(main_hwnd_, kCloseHideFallbackTimerId);
      ::ShowWindow(main_hwnd_, SW_HIDE);
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "shell.isMainWindowVisible") {
    const bool visible =
        main_hwnd_ && ::IsWindow(main_hwnd_) &&
        (::IsWindowVisible(main_hwnd_) != FALSE);
    result->Success(flutter::EncodableValue(visible));
    return;
  }

  if (method == "shell.confirmExit") {
    result->Success(flutter::EncodableValue(true));
    TriggerForceQuit();
    return;
  }

  if (method == "shell.updatePlaybackState") {
    if (auto active = FindBool(args, "active")) {
      playback_active_ = *active;
    }
    if (auto playing = FindBool(args, "playing")) {
      playing_ = *playing;
    }
    if (auto muted = FindBool(args, "muted")) {
      muted_ = *muted;
    }
    if (auto detached = FindBool(args, "detached")) {
      detached_ = *detached;
    }
    if (auto title = FindString(args, "title")) {
      playback_title_ = Utf16FromUtf8(*title);
    } else if (!playback_active_) {
      playback_title_.clear();
    }
    if (auto pos = FindInt64(args, "positionMs")) {
      position_ms_ = *pos;
    }
    if (auto dur = FindInt64(args, "durationMs")) {
      duration_ms_ = *dur;
    }
    if (auto ratio = FindDouble(args, "aspectRatio")) {
      aspect_ratio_ = *ratio;
    }

    AddOrUpdateTrayIcon(false);
    if (pip_window_) {
      pip_window_->UpdatePlaybackState(playing_, muted_, playback_title_,
                                       position_ms_, duration_ms_,
                                       aspect_ratio_);
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "pip.show") {
    if (auto ratio = FindDouble(args, "aspectRatio")) {
      aspect_ratio_ = *ratio;
    }
    if (auto title = FindString(args, "title")) {
      playback_title_ = Utf16FromUtf8(*title);
    }
    if (auto playing = FindBool(args, "playing")) {
      playing_ = *playing;
    }
    if (auto muted = FindBool(args, "muted")) {
      muted_ = *muted;
    }
    if (auto pos = FindInt64(args, "positionMs")) {
      position_ms_ = *pos;
    }
    if (auto dur = FindInt64(args, "durationMs")) {
      duration_ms_ = *dur;
    }
    playback_active_ = true;
    detached_ = true;
    AddOrUpdateTrayIcon(false);

    int64_t hwnd_value = 0;
    if (pip_window_ &&
        pip_window_->Show(aspect_ratio_, playback_title_, playing_, muted_,
                          position_ms_, duration_ms_)) {
      hwnd_value = static_cast<int64_t>(
          reinterpret_cast<intptr_t>(pip_window_->video_hwnd()));
    }
    result->Success(flutter::EncodableValue(hwnd_value));
    return;
  }

  if (method == "pip.hide") {
    if (pip_window_) {
      pip_window_->Hide();
    }
    detached_ = false;
    result->Success(flutter::EncodableValue(true));
    return;
  }

  result->NotImplemented();
}

void DesktopShellPlugin::AddOrUpdateTrayIcon(bool force_readd) {
  if (!main_hwnd_ || !::IsWindow(main_hwnd_) || force_quit_) {
    return;
  }

  const std::wstring effective_tooltip = ComputeEffectiveTooltip();
  if (!force_readd && tray_icon_added_ &&
      effective_tooltip == last_applied_tooltip_) {
    return;
  }

  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = main_hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  nid.uCallbackMessage = kTrayCallbackMessage;
  nid.hIcon = app_icon_;
  CopyTrayTooltipSafe(nid.szTip, effective_tooltip);

  if (!tray_icon_added_ || force_readd) {
    if (::Shell_NotifyIconW(NIM_ADD, &nid)) {
      tray_icon_added_ = true;
      last_applied_tooltip_ = effective_tooltip;
      return;
    }
  }

  if (::Shell_NotifyIconW(NIM_MODIFY, &nid)) {
    tray_icon_added_ = true;
    last_applied_tooltip_ = effective_tooltip;
  }
}

void DesktopShellPlugin::RemoveTrayIcon() {
  if (!tray_icon_added_ || !main_hwnd_) {
    return;
  }
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = main_hwnd_;
  nid.uID = kTrayIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_icon_added_ = false;
  last_applied_tooltip_.clear();
}

std::wstring DesktopShellPlugin::ComputeEffectiveTooltip() const {
  const std::wstring& base =
      configured_tooltip_.empty() ? std::wstring(kDefaultTooltip)
                                  : configured_tooltip_;
  if (playback_active_ && !playback_title_.empty()) {
    return base + L" · " + playback_title_;
  }
  return base;
}

void DesktopShellPlugin::ShowTrayContextMenu() {
  if (!main_hwnd_ || !::IsWindow(main_hwnd_)) {
    return;
  }

  HMENU menu = ::CreatePopupMenu();
  if (!menu) {
    return;
  }

  ::AppendMenuW(menu, MF_STRING, kCmdShowMainWindow, L"显示轻影");
  ::SetMenuDefaultItem(menu, kCmdShowMainWindow, FALSE);

  if (playback_active_) {
    ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    ::AppendMenuW(menu, MF_STRING, kCmdTogglePlayback,
                  playing_ ? L"暂停播放" : L"继续播放");
    if (detached_) {
      ::AppendMenuW(menu, MF_STRING, kCmdExpandToMain, L"回到主窗口播放");
      ::AppendMenuW(menu, MF_STRING, kCmdClosePip, L"关闭小窗播放");
    }
  }

  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kCmdExitApp, L"退出轻影");

  POINT cursor{};
  ::GetCursorPos(&cursor);
  ::SetForegroundWindow(main_hwnd_);
  const UINT selected = static_cast<UINT>(::TrackPopupMenu(
      menu, TPM_RIGHTBUTTON | TPM_RETURNCMD | TPM_NONOTIFY, cursor.x, cursor.y,
      0, main_hwnd_, nullptr));
  ::PostMessageW(main_hwnd_, WM_NULL, 0, 0);
  ::DestroyMenu(menu);

  switch (selected) {
    case kCmdShowMainWindow:
      RestoreAndActivateMainWindow(true);
      break;
    case kCmdTogglePlayback:
      OnPipAction(DesktopPipAction{"togglePlay", std::nullopt});
      break;
    case kCmdExpandToMain:
      RestoreAndActivateMainWindow(false);
      OnPipAction(DesktopPipAction{"expand", std::nullopt});
      break;
    case kCmdClosePip:
      OnPipAction(DesktopPipAction{"close", std::nullopt});
      break;
    case kCmdExitApp:
      RequestAppExit();
      break;
    default:
      break;
  }
}

void DesktopShellPlugin::RestoreAndActivateMainWindow(bool notify_dart) {
  if (!main_hwnd_ || !::IsWindow(main_hwnd_)) {
    return;
  }
  ::KillTimer(main_hwnd_, kCloseHideFallbackTimerId);
  if (::IsIconic(main_hwnd_)) {
    ::ShowWindow(main_hwnd_, SW_RESTORE);
  } else {
    ::ShowWindow(main_hwnd_, SW_SHOW);
  }
  ::SetForegroundWindow(main_hwnd_);

  if (notify_dart) {
    InvokeChannel("shell.onMainWindowActivated", nullptr);
  }
}

void DesktopShellPlugin::RequestAppExit() {
  if (!main_hwnd_ || !::IsWindow(main_hwnd_)) {
    return;
  }
  ::KillTimer(main_hwnd_, kCloseHideFallbackTimerId);

  if (force_quit_) {
    TriggerForceQuit();
    return;
  }

  if (!exit_in_progress_) {
    exit_in_progress_ = true;
    InvokeChannel("shell.onExitRequested", nullptr);
    ::SetTimer(main_hwnd_, kExitFailsafeTimerId, kExitFailsafeMs, nullptr);
  }
}

void DesktopShellPlugin::TriggerForceQuit() {
  force_quit_ = true;
  exit_in_progress_ = true;

  if (main_hwnd_ && ::IsWindow(main_hwnd_)) {
    ::KillTimer(main_hwnd_, kCloseHideFallbackTimerId);
    ::KillTimer(main_hwnd_, kExitFailsafeTimerId);
  }

  if (pip_window_) {
    pip_window_->Shutdown();
  }
  RemoveTrayIcon();

  // 通过异步投递 WM_CLOSE 回到顶层消息泵销毁窗口，避免在 BinaryMessenger 回调栈内重入销毁引擎。
  if (main_hwnd_ && ::IsWindow(main_hwnd_)) {
    ::PostMessageW(main_hwnd_, WM_CLOSE, 0, 0);
  }
}

void DesktopShellPlugin::OnPipAction(const DesktopPipAction& event) {
  flutter::EncodableMap payload;
  payload.emplace(flutter::EncodableValue("action"),
                  flutter::EncodableValue(event.action));
  if (event.value.has_value()) {
    const double val = *event.value;
    payload.emplace(flutter::EncodableValue("value"),
                    flutter::EncodableValue(val));
    if (event.action == "seekFraction") {
      payload.emplace(flutter::EncodableValue("fraction"),
                      flutter::EncodableValue(val));
    } else if (event.action == "volumeDelta") {
      payload.emplace(flutter::EncodableValue("delta"),
                      flutter::EncodableValue(val));
    }
  }
  InvokeChannel("pip.onAction",
                std::make_unique<flutter::EncodableValue>(std::move(payload)));
}

void DesktopShellPlugin::InvokeChannel(
    const std::string& method,
    std::unique_ptr<flutter::EncodableValue> arguments) {
  if (channel_) {
    channel_->InvokeMethod(method, std::move(arguments));
  }
}
