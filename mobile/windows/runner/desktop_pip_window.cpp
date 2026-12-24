// 桌面置顶视频小窗与 GDI+ 分层透明 HUD 控制层实现。
// 协作关系：DesktopShellPlugin 负责初始化 GDI+ 并转发 MethodChannel 指令与事件；
// 本文件管理无 owner 置顶宿主窗（frame_hwnd_）、禁用态视频子窗（video_hwnd_）与
// 分层 HUD 窗（overlay_hwnd_）。所有方法均须在 Win32 主消息循环线程调用。

#include "desktop_pip_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>
#include <objidl.h>

#include <algorithm>
#include <cmath>
#include <cstring>

using std::max;
using std::min;
#include <gdiplus.h>

#include "resource.h"

namespace {

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif

constexpr DWORD kDwmCornerPreferenceRound = 2;

constexpr wchar_t kPipFrameClassName[] = L"LUMA_DESKTOP_PIP_FRAME_WINDOW";
constexpr wchar_t kPipOverlayClassName[] = L"LUMA_DESKTOP_PIP_OVERLAY_WINDOW";

constexpr COLORREF kPipBackgroundColor = RGB(14, 13, 12);

constexpr UINT_PTR kHudAutoHideTimerId = 0x50495001;
constexpr UINT_PTR kCursorWatchTimerId = 0x50495002;
constexpr UINT kHudAutoHideDelayMs = 2200;
constexpr UINT kCursorWatchIntervalMs = 160;

constexpr double kDefaultAspectRatio = 16.0 / 9.0;
constexpr double kMinAspectRatio = 0.45;
constexpr double kMaxAspectRatio = 2.6;

bool g_pip_classes_registered = false;

int ExtractXParam(LPARAM lparam) noexcept {
  return static_cast<int>(static_cast<short>(LOWORD(lparam)));
}

int ExtractYParam(LPARAM lparam) noexcept {
  return static_cast<int>(static_cast<short>(HIWORD(lparam)));
}

double NormalizeAspectRatio(double ratio) noexcept {
  if (!std::isfinite(ratio) || ratio <= 0.0) {
    return kDefaultAspectRatio;
  }
  return std::clamp(ratio, kMinAspectRatio, kMaxAspectRatio);
}

int ScaleDp(double dp, double scale) noexcept {
  return static_cast<int>(std::lround(dp * scale));
}

// 通过 RtlGetVersion 判断系统是否为 Windows 11（Build >= 22000），以便对分层 HUD
// 同步应用与 DWM 原生圆角一致的裁剪边界。
bool IsWindows11OrLater() noexcept {
  static int cached = -1;
  if (cached >= 0) {
    return cached == 1;
  }
  using RtlGetVersionFn = LONG(WINAPI*)(PRTL_OSVERSIONINFOW);
  HMODULE ntdll = ::GetModuleHandleW(L"ntdll.dll");
  if (!ntdll) {
    cached = 0;
    return false;
  }
  auto fn = reinterpret_cast<RtlGetVersionFn>(
      ::GetProcAddress(ntdll, "RtlGetVersion"));
  if (!fn) {
    cached = 0;
    return false;
  }
  RTL_OSVERSIONINFOW osvi{};
  osvi.dwOSVersionInfoSize = sizeof(osvi);
  if (fn(&osvi) == 0 && osvi.dwBuildNumber >= 22000) {
    cached = 1;
    return true;
  }
  cached = 0;
  return false;
}

void AddRoundedRectPath(Gdiplus::GraphicsPath* path,
                        const Gdiplus::RectF& rect,
                        float radius) {
  if (radius <= 0.5f) {
    path->AddRectangle(rect);
    return;
  }
  const float diameter = std::min({radius * 2.0f, rect.Width, rect.Height});
  path->AddArc(rect.X, rect.Y, diameter, diameter, 180.0f, 90.0f);
  path->AddArc(rect.GetRight() - diameter, rect.Y, diameter, diameter, 270.0f,
               90.0f);
  path->AddArc(rect.GetRight() - diameter, rect.GetBottom() - diameter,
               diameter, diameter, 0.0f, 90.0f);
  path->AddArc(rect.X, rect.GetBottom() - diameter, diameter, diameter, 90.0f,
               90.0f);
  path->CloseFigure();
}

Gdiplus::RectF ToRectF(const RECT& r) noexcept {
  return Gdiplus::RectF(static_cast<float>(r.left), static_cast<float>(r.top),
                        static_cast<float>(r.right - r.left),
                        static_cast<float>(r.bottom - r.top));
}

// 绘制圆形暗透底色按钮，悬停与按下状态分别提升对比度与琥珀色描边反馈。
void DrawCircleButtonBackdrop(Gdiplus::Graphics* g,
                              const RECT& rect,
                              bool hovered,
                              bool pressed,
                              double scale) {
  Gdiplus::RectF rf = ToRectF(rect);
  Gdiplus::Color fill_color(142, 18, 17, 16);
  Gdiplus::Color border_color(58, 255, 255, 255);
  if (pressed) {
    fill_color = Gdiplus::Color(216, 212, 120, 42);
    border_color = Gdiplus::Color(235, 255, 224, 190);
  } else if (hovered) {
    fill_color = Gdiplus::Color(200, 42, 39, 36);
    border_color = Gdiplus::Color(135, 255, 255, 255);
  }

  Gdiplus::SolidBrush brush(fill_color);
  g->FillEllipse(&brush, rf);

  Gdiplus::Pen border_pen(border_color,
                          static_cast<float>(std::max(1.0, 1.0 * scale)));
  g->DrawEllipse(&border_pen, rf);
}

// 绘制左上角「还原到主窗口」四角外扩矢量图标。
void DrawExpandIcon(Gdiplus::Graphics* g, const RECT& rect, double scale) {
  const float cx = (rect.left + rect.right) * 0.5f;
  const float cy = (rect.top + rect.bottom) * 0.5f;
  const float half = static_cast<float>(6.2 * scale);
  const float arm = static_cast<float>(4.2 * scale);

  Gdiplus::Pen pen(Gdiplus::Color(245, 255, 255, 255),
                   static_cast<float>(1.75 * scale));
  pen.SetStartCap(Gdiplus::LineCapRound);
  pen.SetEndCap(Gdiplus::LineCapRound);
  pen.SetLineJoin(Gdiplus::LineJoinRound);

  // 左上角与右上角外扩折线
  const Gdiplus::PointF tl[3] = {
      {cx - half, cy - half + arm},
      {cx - half, cy - half},
      {cx - half + arm, cy - half},
  };
  const Gdiplus::PointF tr[3] = {
      {cx + half - arm, cy - half},
      {cx + half, cy - half},
      {cx + half, cy - half + arm},
  };
  // 左下角与右下角外扩折线
  const Gdiplus::PointF bl[3] = {
      {cx - half, cy + half - arm},
      {cx - half, cy + half},
      {cx - half + arm, cy + half},
  };
  const Gdiplus::PointF br[3] = {
      {cx + half - arm, cy + half},
      {cx + half, cy + half},
      {cx + half, cy + half - arm},
  };

  g->DrawLines(&pen, tl, 3);
  g->DrawLines(&pen, tr, 3);
  g->DrawLines(&pen, bl, 3);
  g->DrawLines(&pen, br, 3);
}

// 绘制右上角「关闭小窗」叉号图标。
void DrawCloseIcon(Gdiplus::Graphics* g, const RECT& rect, double scale) {
  const float cx = (rect.left + rect.right) * 0.5f;
  const float cy = (rect.top + rect.bottom) * 0.5f;
  const float half = static_cast<float>(5.0 * scale);

  Gdiplus::Pen pen(Gdiplus::Color(245, 255, 255, 255),
                   static_cast<float>(1.8 * scale));
  pen.SetStartCap(Gdiplus::LineCapRound);
  pen.SetEndCap(Gdiplus::LineCapRound);

  g->DrawLine(&pen, cx - half, cy - half, cx + half, cy + half);
  g->DrawLine(&pen, cx + half, cy - half, cx - half, cy + half);
}

// 绘制快退/快进双箭头图标（direction < 0 为快退，> 0 为快进）。
void DrawDoubleChevronIcon(Gdiplus::Graphics* g,
                           const RECT& rect,
                           int direction,
                           double scale) {
  const float cx = (rect.left + rect.right) * 0.5f;
  const float cy = (rect.top + rect.bottom) * 0.5f;
  const float dir = direction < 0 ? -1.0f : 1.0f;
  const float dx = static_cast<float>(4.2 * scale) * dir;
  const float dy = static_cast<float>(4.8 * scale);
  const float shift = static_cast<float>(2.7 * scale) * dir;

  Gdiplus::Pen pen(Gdiplus::Color(245, 255, 255, 255),
                   static_cast<float>(1.8 * scale));
  pen.SetStartCap(Gdiplus::LineCapRound);
  pen.SetEndCap(Gdiplus::LineCapRound);
  pen.SetLineJoin(Gdiplus::LineJoinRound);

  const float c1x = cx - shift;
  const Gdiplus::PointF first[3] = {
      {c1x - dx * 0.5f, cy - dy},
      {c1x + dx * 0.5f, cy},
      {c1x - dx * 0.5f, cy + dy},
  };
  const float c2x = cx + shift;
  const Gdiplus::PointF second[3] = {
      {c2x - dx * 0.5f, cy - dy},
      {c2x + dx * 0.5f, cy},
      {c2x - dx * 0.5f, cy + dy},
  };

  g->DrawLines(&pen, first, 3);
  g->DrawLines(&pen, second, 3);
}

// 绘制主圆钮播放三角或双竖线暂停图标。
void DrawPlayPauseIcon(Gdiplus::Graphics* g,
                       const RECT& rect,
                       bool playing,
                       double scale) {
  const float cx = (rect.left + rect.right) * 0.5f;
  const float cy = (rect.top + rect.bottom) * 0.5f;

  if (playing) {
    const float gap = static_cast<float>(3.4 * scale);
    const float half_h = static_cast<float>(6.2 * scale);
    Gdiplus::Pen pen(Gdiplus::Color(250, 255, 255, 255),
                     static_cast<float>(2.7 * scale));
    pen.SetStartCap(Gdiplus::LineCapRound);
    pen.SetEndCap(Gdiplus::LineCapRound);
    g->DrawLine(&pen, cx - gap, cy - half_h, cx - gap, cy + half_h);
    g->DrawLine(&pen, cx + gap, cy - half_h, cx + gap, cy + half_h);
  } else {
    const float offset = static_cast<float>(1.2 * scale);
    const float half_w = static_cast<float>(5.8 * scale);
    const float half_h = static_cast<float>(6.8 * scale);
    const Gdiplus::PointF tri[3] = {
        {cx - half_w * 0.75f + offset, cy - half_h},
        {cx + half_w + offset, cy},
        {cx - half_w * 0.75f + offset, cy + half_h},
    };
    Gdiplus::SolidBrush brush(Gdiplus::Color(250, 255, 255, 255));
    g->FillPolygon(&brush, tri, 3);
  }
}

// 绘制扬声器与声波（或静音斜杠）图标。
void DrawVolumeIcon(Gdiplus::Graphics* g,
                    const RECT& rect,
                    bool muted,
                    double scale) {
  const float cx = (rect.left + rect.right) * 0.5f;
  const float cy = (rect.top + rect.bottom) * 0.5f;
  const float s = static_cast<float>(scale);

  const Gdiplus::PointF cone[6] = {
      {cx - 6.2f * s, cy - 2.3f * s},
      {cx - 3.4f * s, cy - 2.3f * s},
      {cx - 0.2f * s, cy - 5.4f * s},
      {cx - 0.2f * s, cy + 5.4f * s},
      {cx - 3.4f * s, cy + 2.3f * s},
      {cx - 6.2f * s, cy + 2.3f * s},
  };
  Gdiplus::SolidBrush brush(Gdiplus::Color(245, 255, 255, 255));
  g->FillPolygon(&brush, cone, 6);

  Gdiplus::Pen pen(Gdiplus::Color(245, 255, 255, 255), 1.65f * s);
  pen.SetStartCap(Gdiplus::LineCapRound);
  pen.SetEndCap(Gdiplus::LineCapRound);

  if (!muted) {
    g->DrawArc(&pen, cx - 1.2f * s, cy - 3.6f * s, 5.2f * s, 7.2f * s, -48.0f,
               96.0f);
    g->DrawArc(&pen, cx - 1.8f * s, cy - 6.0f * s, 8.8f * s, 12.0f * s, -48.0f,
               96.0f);
  } else {
    g->DrawLine(&pen, cx + 2.0f * s, cy - 3.0f * s, cx + 6.4f * s,
                cy + 3.0f * s);
    g->DrawLine(&pen, cx + 6.4f * s, cy - 3.0f * s, cx + 2.0f * s,
                cy + 3.0f * s);
    Gdiplus::Pen slash_pen(Gdiplus::Color(235, 232, 130, 58), 1.7f * s);
    slash_pen.SetStartCap(Gdiplus::LineCapRound);
    slash_pen.SetEndCap(Gdiplus::LineCapRound);
    g->DrawLine(&slash_pen, cx - 6.4f * s, cy - 5.8f * s, cx + 6.4f * s,
                cy + 5.8f * s);
  }
}

}  // namespace

DesktopPipWindow::DesktopPipWindow(HWND main_hwnd,
                                   ActionCallback action_callback)
    : main_hwnd_(main_hwnd), action_callback_(std::move(action_callback)) {
  bg_brush_ = ::CreateSolidBrush(kPipBackgroundColor);
}

DesktopPipWindow::~DesktopPipWindow() {
  Shutdown();
  if (bg_brush_) {
    ::DeleteObject(bg_brush_);
    bg_brush_ = nullptr;
  }
}

bool DesktopPipWindow::Show(double aspect_ratio,
                            const std::wstring& title,
                            bool playing,
                            bool muted,
                            int64_t position_ms,
                            int64_t duration_ms) {
  if (!EnsureCreated()) {
    return false;
  }

  aspect_ratio_ = NormalizeAspectRatio(aspect_ratio);
  title_ = title;
  playing_ = playing;
  muted_ = muted;
  position_ms_ = std::max<int64_t>(0, position_ms);
  duration_ms_ = std::max<int64_t>(0, duration_ms);

  const RECT bounds = ComputeTargetBounds(aspect_ratio_);
  const int width = bounds.right - bounds.left;
  const int height = bounds.bottom - bounds.top;

  in_programmatic_bounds_change_ = true;
  ::SetWindowPos(frame_hwnd_, HWND_TOPMOST, bounds.left, bounds.top, width,
                 height, SWP_SHOWWINDOW);
  in_programmatic_bounds_change_ = false;

  ResizeVideoChild();
  SyncOverlayBounds();
  ::ShowWindow(overlay_hwnd_, SW_SHOWNOACTIVATE);

  controls_visible_ = true;
  RenderOverlay();
  ShowControlsAndResetTimer();
  return true;
}

void DesktopPipWindow::Hide() {
  StopHudTimers();
  pending_window_drag_ = false;
  seeking_drag_ = false;
  pressed_control_ = ControlId::kNone;
  hovered_control_ = ControlId::kNone;
  progress_hovered_ = false;

  if (overlay_hwnd_ && ::IsWindow(overlay_hwnd_)) {
    ::ShowWindow(overlay_hwnd_, SW_HIDE);
  }
  if (frame_hwnd_ && ::IsWindow(frame_hwnd_)) {
    ::ShowWindow(frame_hwnd_, SW_HIDE);
  }
}

void DesktopPipWindow::UpdatePlaybackState(bool playing,
                                           bool muted,
                                           const std::wstring& title,
                                           int64_t position_ms,
                                           int64_t duration_ms,
                                           double aspect_ratio) {
  const double normalized_aspect = NormalizeAspectRatio(aspect_ratio);
  const bool aspect_changed =
      std::abs(normalized_aspect - aspect_ratio_) > 0.01;
  const bool visual_state_changed =
      (playing != playing_) || (muted != muted_) || (title != title_);

  playing_ = playing;
  muted_ = muted;
  title_ = title;
  position_ms_ = std::max<int64_t>(0, position_ms);
  duration_ms_ = std::max<int64_t>(0, duration_ms);
  aspect_ratio_ = normalized_aspect;

  if (!IsVisible()) {
    return;
  }

  if (aspect_changed) {
    const RECT bounds = ComputeTargetBounds(aspect_ratio_);
    in_programmatic_bounds_change_ = true;
    ::SetWindowPos(frame_hwnd_, HWND_TOPMOST, bounds.left, bounds.top,
                   bounds.right - bounds.left, bounds.bottom - bounds.top,
                   SWP_NOACTIVATE);
    in_programmatic_bounds_change_ = false;
    ResizeVideoChild();
    SyncOverlayBounds();
  }

  // 进入暂停态时常驻展示控制层；恢复播放时启动自动隐藏计时。
  if (!playing_ && !controls_visible_) {
    controls_visible_ = true;
    RenderOverlay();
    return;
  }
  if (visual_state_changed && playing_ && controls_visible_) {
    ShowControlsAndResetTimer();
  }

  RECT client{};
  ::GetClientRect(frame_hwnd_, &client);
  const int width = client.right - client.left;
  int current_progress_px = 0;
  if (duration_ms_ > 0 && width > 0) {
    const double ratio = std::clamp(
        static_cast<double>(position_ms_) / static_cast<double>(duration_ms_),
        0.0, 1.0);
    current_progress_px = static_cast<int>(std::lround(ratio * width));
  }

  if (visual_state_changed || aspect_changed ||
      current_progress_px != last_rendered_progress_px_) {
    RenderOverlay();
  }
}

void DesktopPipWindow::Shutdown() {
  StopHudTimers();
  allow_destroy_ = true;

  if (overlay_hwnd_) {
    if (::IsWindow(overlay_hwnd_)) {
      ::DestroyWindow(overlay_hwnd_);
    }
    overlay_hwnd_ = nullptr;
  }
  if (frame_hwnd_) {
    if (::IsWindow(frame_hwnd_)) {
      ::DestroyWindow(frame_hwnd_);
    }
    frame_hwnd_ = nullptr;
    video_hwnd_ = nullptr;
  }

  ReleaseDibBuffer();
}

HWND DesktopPipWindow::video_hwnd() {
  if (!video_hwnd_) {
    EnsureCreated();
  }
  return video_hwnd_;
}

bool DesktopPipWindow::IsVisible() const {
  return frame_hwnd_ != nullptr && ::IsWindow(frame_hwnd_) &&
         (::IsWindowVisible(frame_hwnd_) != FALSE);
}

bool DesktopPipWindow::EnsureCreated() {
  if (frame_hwnd_ && video_hwnd_ && overlay_hwnd_ && ::IsWindow(frame_hwnd_) &&
      ::IsWindow(video_hwnd_) && ::IsWindow(overlay_hwnd_)) {
    return true;
  }

  HINSTANCE instance = ::GetModuleHandleW(nullptr);
  if (!g_pip_classes_registered) {
    WNDCLASSEXW frame_cls{};
    frame_cls.cbSize = sizeof(frame_cls);
    frame_cls.style = CS_HREDRAW | CS_VREDRAW | CS_DBLCLKS;
    frame_cls.lpfnWndProc = DesktopPipWindow::FrameWndProc;
    frame_cls.hInstance = instance;
    frame_cls.hIcon = ::LoadIconW(instance, MAKEINTRESOURCEW(IDI_APP_ICON));
    frame_cls.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
    frame_cls.hbrBackground = ::CreateSolidBrush(kPipBackgroundColor);
    frame_cls.lpszClassName = kPipFrameClassName;
    ::RegisterClassExW(&frame_cls);

    WNDCLASSEXW overlay_cls{};
    overlay_cls.cbSize = sizeof(overlay_cls);
    overlay_cls.style = CS_HREDRAW | CS_VREDRAW | CS_DBLCLKS;
    overlay_cls.lpfnWndProc = DesktopPipWindow::OverlayWndProc;
    overlay_cls.hInstance = instance;
    overlay_cls.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
    overlay_cls.hbrBackground = nullptr;
    overlay_cls.lpszClassName = kPipOverlayClassName;
    ::RegisterClassExW(&overlay_cls);

    g_pip_classes_registered = true;
  }

  // 绝不能把 main_hwnd_ 设为 frame_hwnd_ 的 owner，否则隐藏主窗口到托盘时会连带隐藏小窗。
  frame_hwnd_ = ::CreateWindowExW(
      WS_EX_TOPMOST | WS_EX_TOOLWINDOW, kPipFrameClassName, L"轻影小窗",
      WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, 0, 0, 400,
      225, nullptr, nullptr, instance, this);
  if (!frame_hwnd_) {
    return false;
  }

  BOOL dark_mode = TRUE;
  ::DwmSetWindowAttribute(frame_hwnd_, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &dark_mode, sizeof(dark_mode));
  DWORD corner_pref = kDwmCornerPreferenceRound;
  ::DwmSetWindowAttribute(frame_hwnd_, DWMWA_WINDOW_CORNER_PREFERENCE,
                          &corner_pref, sizeof(corner_pref));
  ::SetWindowPos(
      frame_hwnd_, nullptr, 0, 0, 0, 0,
      SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);

  // WS_DISABLED 让鼠标命中、滚轮与双击穿透回 frame_hwnd_，同时不影响 libmpv D3D11 SwapChain 渲染。
  video_hwnd_ = ::CreateWindowExW(
      0, L"STATIC", L"", WS_CHILD | WS_VISIBLE | WS_DISABLED, 0, 0, 400, 225,
      frame_hwnd_, nullptr, instance, nullptr);
  if (!video_hwnd_) {
    Shutdown();
    return false;
  }

  // overlay_hwnd_ 以 frame_hwnd_ 为 owner，由系统内核保证 Z 序始终贴合在视频表面正上方。
  overlay_hwnd_ = ::CreateWindowExW(
      WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, kPipOverlayClassName,
      L"", WS_POPUP, 0, 0, 400, 225, frame_hwnd_, nullptr, instance, this);
  if (!overlay_hwnd_) {
    Shutdown();
    return false;
  }

  allow_destroy_ = false;
  return true;
}

RECT DesktopPipWindow::ComputeTargetBounds(double aspect_ratio) const {
  const double ratio = NormalizeAspectRatio(aspect_ratio);

  HMONITOR monitor = nullptr;
  if (has_saved_bounds_) {
    const POINT saved_pt{saved_x_, saved_y_};
    monitor = ::MonitorFromPoint(saved_pt, MONITOR_DEFAULTTONEAREST);
  } else if (main_hwnd_ && ::IsWindow(main_hwnd_)) {
    monitor = ::MonitorFromWindow(main_hwnd_, MONITOR_DEFAULTTONEAREST);
  } else {
    const POINT origin{0, 0};
    monitor = ::MonitorFromPoint(origin, MONITOR_DEFAULTTOPRIMARY);
  }

  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (!::GetMonitorInfoW(monitor, &mi)) {
    mi.rcWork = RECT{0, 0, 1920, 1080};
  }

  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  if (dpi == 0) {
    dpi = 96;
  }
  const double scale = static_cast<double>(dpi) / 96.0;
  const SIZE min_size = ComputeMinTrackSize(scale);

  const int work_w = std::max<int>(min_size.cx, mi.rcWork.right - mi.rcWork.left);
  const int work_h = std::max<int>(min_size.cy, mi.rcWork.bottom - mi.rcWork.top);

  int width = 0;
  int height = 0;
  if (has_saved_bounds_ && saved_width_ > 0) {
    width = std::clamp<int>(saved_width_, min_size.cx, work_w);
    height = static_cast<int>(std::lround(width / ratio));
    if (height > work_h) {
      height = work_h;
      width = static_cast<int>(std::lround(height * ratio));
    }
  } else if (ratio < 1.0) {
    height = ScaleDp(420.0, scale);
    width = static_cast<int>(std::lround(height * ratio));
  } else {
    width = ScaleDp(400.0, scale);
    height = static_cast<int>(std::lround(width / ratio));
  }

  if (width < min_size.cx) {
    width = min_size.cx;
    height = static_cast<int>(std::lround(width / ratio));
  }
  if (height < min_size.cy) {
    height = min_size.cy;
    width = static_cast<int>(std::lround(height * ratio));
  }
  if (width > work_w) {
    width = work_w;
    height = static_cast<int>(std::lround(width / ratio));
  }
  if (height > work_h) {
    height = work_h;
    width = static_cast<int>(std::lround(height * ratio));
  }

  int x = 0;
  int y = 0;
  if (has_saved_bounds_) {
    x = std::clamp<int>(saved_x_, mi.rcWork.left,
                        std::max<int>(mi.rcWork.left, mi.rcWork.right - width));
    y = std::clamp<int>(saved_y_, mi.rcWork.top,
                        std::max<int>(mi.rcWork.top, mi.rcWork.bottom - height));
  } else {
    const int margin = ScaleDp(24.0, scale);
    x = std::max<int>(mi.rcWork.left, mi.rcWork.right - width - margin);
    y = std::max<int>(mi.rcWork.top, mi.rcWork.bottom - height - margin);
  }

  return RECT{x, y, x + width, y + height};
}

double DesktopPipWindow::GetScaleFactor() const {
  if (frame_hwnd_ && ::IsWindow(frame_hwnd_)) {
    const UINT dpi = ::GetDpiForWindow(frame_hwnd_);
    if (dpi > 0) {
      return static_cast<double>(dpi) / 96.0;
    }
  }
  if (main_hwnd_ && ::IsWindow(main_hwnd_)) {
    HMONITOR monitor =
        ::MonitorFromWindow(main_hwnd_, MONITOR_DEFAULTTONEAREST);
    const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
    if (dpi > 0) {
      return static_cast<double>(dpi) / 96.0;
    }
  }
  return 1.0;
}

SIZE DesktopPipWindow::ComputeMinTrackSize(double scale) const {
  const double ratio = NormalizeAspectRatio(aspect_ratio_);
  const int base_min_w = ScaleDp(240.0, scale);
  const int base_min_h = ScaleDp(135.0, scale);

  int min_w = base_min_w;
  int min_h = static_cast<int>(std::lround(min_w / ratio));
  if (min_h < base_min_h) {
    min_h = base_min_h;
    min_w = std::max(base_min_w, static_cast<int>(std::lround(min_h * ratio)));
  }
  return SIZE{min_w, min_h};
}

void DesktopPipWindow::ResizeVideoChild() {
  if (!frame_hwnd_ || !video_hwnd_) {
    return;
  }
  RECT client{};
  if (::GetClientRect(frame_hwnd_, &client)) {
    ::SetWindowPos(video_hwnd_, nullptr, 0, 0, client.right - client.left,
                   client.bottom - client.top, SWP_NOZORDER | SWP_NOACTIVATE);
  }
}

void DesktopPipWindow::SyncOverlayBounds() {
  if (!frame_hwnd_ || !overlay_hwnd_ || !::IsWindow(frame_hwnd_) ||
      !::IsWindow(overlay_hwnd_)) {
    return;
  }
  RECT rect{};
  if (::GetWindowRect(frame_hwnd_, &rect)) {
    ::SetWindowPos(overlay_hwnd_, HWND_TOPMOST, rect.left, rect.top,
                   rect.right - rect.left, rect.bottom - rect.top,
                   SWP_NOACTIVATE);
  }
}

void DesktopPipWindow::UpdateControlLayout(int width,
                                           int height,
                                           double scale) {
  const int top_pad = ScaleDp(10.0, scale);
  const int side_pad = ScaleDp(10.0, scale);
  const int small_btn = ScaleDp(34.0, scale);
  const int main_btn = ScaleDp(40.0, scale);
  const int gap = ScaleDp(10.0, scale);

  expand_btn_rect_ =
      RECT{side_pad, top_pad, side_pad + small_btn, top_pad + small_btn};
  close_btn_rect_ = RECT{width - side_pad - small_btn, top_pad,
                         width - side_pad, top_pad + small_btn};

  // 底部留开 8dp 缩放边缘，进度条热区占其上方完整 14dp 高度。
  const int resize_inset = std::max(6, ScaleDp(8.0, scale));
  const int progress_hit_h = ScaleDp(14.0, scale);
  const int progress_bottom = height - resize_inset;
  const int progress_top = progress_bottom - progress_hit_h;
  const int progress_left = ScaleDp(14.0, scale);
  const int progress_right = std::max(progress_left + ScaleDp(40.0, scale),
                                      width - ScaleDp(18.0, scale));
  progress_hit_rect_ =
      RECT{progress_left, progress_top, progress_right, progress_bottom};

  // 中下部控制行：快退 10s、播放/暂停（40dp 主圆钮）、快进 10s、静音切换。
  const int total_row_w = small_btn * 3 + main_btn + gap * 3;
  const int start_x = (width - total_row_w) / 2;
  const int row_center_y = progress_top - ScaleDp(4.0, scale) - main_btn / 2;

  int x = start_x;
  seek_back_btn_rect_ = RECT{x, row_center_y - small_btn / 2, x + small_btn,
                             row_center_y - small_btn / 2 + small_btn};
  x += small_btn + gap;

  play_pause_btn_rect_ = RECT{x, row_center_y - main_btn / 2, x + main_btn,
                              row_center_y - main_btn / 2 + main_btn};
  x += main_btn + gap;

  seek_fwd_btn_rect_ = RECT{x, row_center_y - small_btn / 2, x + small_btn,
                            row_center_y - small_btn / 2 + small_btn};
  x += small_btn + gap;

  mute_btn_rect_ = RECT{x, row_center_y - small_btn / 2, x + small_btn,
                        row_center_y - small_btn / 2 + small_btn};
}

bool DesktopPipWindow::EnsureDibBuffer(int width, int height) {
  if (width <= 0 || height <= 0) {
    return false;
  }
  if (dib_dc_ && dib_bitmap_ && dib_bits_ && dib_width_ == width &&
      dib_height_ == height) {
    return true;
  }

  ReleaseDibBuffer();

  HDC screen_dc = ::GetDC(nullptr);
  dib_dc_ = ::CreateCompatibleDC(screen_dc);
  ::ReleaseDC(nullptr, screen_dc);
  if (!dib_dc_) {
    return false;
  }

  BITMAPINFO bmi{};
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = width;
  bmi.bmiHeader.biHeight = -height;  // 自顶向下 DIB，与 GDI+ 扫描行方向一致
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;

  dib_bitmap_ = ::CreateDIBSection(dib_dc_, &bmi, DIB_RGB_COLORS, &dib_bits_,
                                   nullptr, 0);
  if (!dib_bitmap_ || !dib_bits_) {
    ReleaseDibBuffer();
    return false;
  }

  dib_old_bitmap_ = ::SelectObject(dib_dc_, dib_bitmap_);
  dib_width_ = width;
  dib_height_ = height;
  return true;
}

void DesktopPipWindow::ReleaseDibBuffer() {
  if (dib_dc_) {
    if (dib_old_bitmap_) {
      ::SelectObject(dib_dc_, dib_old_bitmap_);
      dib_old_bitmap_ = nullptr;
    }
    ::DeleteDC(dib_dc_);
    dib_dc_ = nullptr;
  }
  if (dib_bitmap_) {
    ::DeleteObject(dib_bitmap_);
    dib_bitmap_ = nullptr;
  }
  dib_bits_ = nullptr;
  dib_width_ = 0;
  dib_height_ = 0;
}

void DesktopPipWindow::RenderOverlay() {
  if (!frame_hwnd_ || !overlay_hwnd_ || !::IsWindow(frame_hwnd_) ||
      !::IsWindow(overlay_hwnd_)) {
    return;
  }

  RECT wnd_rect{};
  if (!::GetWindowRect(frame_hwnd_, &wnd_rect)) {
    return;
  }
  const int width = wnd_rect.right - wnd_rect.left;
  const int height = wnd_rect.bottom - wnd_rect.top;
  if (width <= 0 || height <= 0) {
    return;
  }

  const double scale = GetScaleFactor();
  UpdateControlLayout(width, height, scale);

  if (!EnsureDibBuffer(width, height)) {
    return;
  }

  std::memset(dib_bits_, 0,
              static_cast<size_t>(width) * static_cast<size_t>(height) * 4u);

  const double progress_fraction =
      seeking_drag_
          ? drag_seek_fraction_
          : (duration_ms_ > 0
                 ? std::clamp(static_cast<double>(position_ms_) /
                                  static_cast<double>(duration_ms_),
                              0.0, 1.0)
                 : 0.0);
  last_rendered_progress_px_ =
      static_cast<int>(std::lround(progress_fraction * width));

  const bool show_hud = controls_visible_ || !playing_ || seeking_drag_;

  {
    Gdiplus::Bitmap canvas(width, height, width * 4, PixelFormat32bppARGB,
                           static_cast<BYTE*>(dib_bits_));
    Gdiplus::Graphics g(&canvas);
    g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
    g.SetPixelOffsetMode(Gdiplus::PixelOffsetModeHalf);
    g.SetTextRenderingHint(Gdiplus::TextRenderingHintAntiAliasGridFit);

    if (IsWindows11OrLater()) {
      Gdiplus::GraphicsPath clip_path;
      AddRoundedRectPath(
          &clip_path,
          Gdiplus::RectF(0.0f, 0.0f, static_cast<float>(width),
                         static_cast<float>(height)),
          static_cast<float>(8.0 * scale));
      g.SetClip(&clip_path);
    }

    if (!show_hud) {
      // 沉浸播放态仅在有总时长时于底沿绘制 2dp 低透琥珀进度细线，不遮挡视频主体。
      if (duration_ms_ > 0) {
        const float line_h = static_cast<float>(std::max(1, ScaleDp(2.0, scale)));
        const float y = static_cast<float>(height) - line_h;
        Gdiplus::SolidBrush track_bg(Gdiplus::Color(36, 255, 255, 255));
        g.FillRectangle(&track_bg, 0.0f, y, static_cast<float>(width), line_h);
        const float filled_w =
            static_cast<float>(width * progress_fraction);
        if (filled_w > 0.5f) {
          Gdiplus::SolidBrush active_fg(Gdiplus::Color(150, 212, 120, 42));
          g.FillRectangle(&active_fg, 0.0f, y, filled_w, line_h);
        }
      }
    } else {
      // 顶部与底部柔和暗色渐变遮罩
      const float top_grad_h = std::min(static_cast<float>(height) * 0.38f,
                                        static_cast<float>(66.0 * scale));
      Gdiplus::LinearGradientBrush top_grad(
          Gdiplus::PointF(0.0f, -1.0f),
          Gdiplus::PointF(0.0f, top_grad_h + 1.0f),
          Gdiplus::Color(184, 14, 13, 12), Gdiplus::Color(0, 14, 13, 12));
      top_grad.SetWrapMode(Gdiplus::WrapModeTileFlipXY);
      g.FillRectangle(&top_grad, 0.0f, 0.0f, static_cast<float>(width),
                      top_grad_h);

      const float bot_grad_h = std::min(static_cast<float>(height) * 0.52f,
                                        static_cast<float>(96.0 * scale));
      const float bot_grad_y = static_cast<float>(height) - bot_grad_h;
      Gdiplus::LinearGradientBrush bot_grad(
          Gdiplus::PointF(0.0f, bot_grad_y - 1.0f),
          Gdiplus::PointF(0.0f, static_cast<float>(height) + 1.0f),
          Gdiplus::Color(0, 14, 13, 12), Gdiplus::Color(204, 14, 13, 12));
      bot_grad.SetWrapMode(Gdiplus::WrapModeTileFlipXY);
      g.FillRectangle(&bot_grad, 0.0f, bot_grad_y, static_cast<float>(width),
                      bot_grad_h);

      // 左上角还原主窗口按钮 & 右上角关闭按钮
      DrawCircleButtonBackdrop(&g, expand_btn_rect_,
                               hovered_control_ == ControlId::kExpand,
                               pressed_control_ == ControlId::kExpand, scale);
      DrawExpandIcon(&g, expand_btn_rect_, scale);

      DrawCircleButtonBackdrop(&g, close_btn_rect_,
                               hovered_control_ == ControlId::kClose,
                               pressed_control_ == ControlId::kClose, scale);
      DrawCloseIcon(&g, close_btn_rect_, scale);

      // 顶部居中单行片名（超出自动省略号）
      if (!title_.empty()) {
        const float title_left =
            static_cast<float>(expand_btn_rect_.right + ScaleDp(8.0, scale));
        const float title_right =
            static_cast<float>(close_btn_rect_.left - ScaleDp(8.0, scale));
        if (title_right > title_left + 16.0f) {
          Gdiplus::RectF title_rect(
              title_left, static_cast<float>(expand_btn_rect_.top),
              title_right - title_left,
              static_cast<float>(expand_btn_rect_.bottom -
                                 expand_btn_rect_.top));

          Gdiplus::FontFamily family(L"Microsoft YaHei UI");
          const Gdiplus::FontFamily* active_family = &family;
          Gdiplus::FontFamily fallback_family(L"Segoe UI");
          if (!family.IsAvailable() && fallback_family.IsAvailable()) {
            active_family = &fallback_family;
          }

          Gdiplus::Font font(active_family, static_cast<float>(12.5 * scale),
                             Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
          Gdiplus::StringFormat fmt(Gdiplus::StringFormatFlagsNoWrap);
          fmt.SetAlignment(Gdiplus::StringAlignmentCenter);
          fmt.SetLineAlignment(Gdiplus::StringAlignmentCenter);
          fmt.SetTrimming(Gdiplus::StringTrimmingEllipsisCharacter);

          Gdiplus::RectF shadow_rect = title_rect;
          shadow_rect.Y += static_cast<float>(1.0 * scale);
          Gdiplus::SolidBrush shadow_brush(Gdiplus::Color(130, 0, 0, 0));
          g.DrawString(title_.c_str(), -1, &font, shadow_rect, &fmt,
                       &shadow_brush);

          Gdiplus::SolidBrush text_brush(Gdiplus::Color(244, 255, 255, 255));
          g.DrawString(title_.c_str(), -1, &font, title_rect, &fmt,
                       &text_brush);
        }
      }

      // 中下部 4 个控制按钮：快退 10 秒、播放/暂停、快进 10 秒、静音切换
      DrawCircleButtonBackdrop(&g, seek_back_btn_rect_,
                               hovered_control_ == ControlId::kSeekBackward,
                               pressed_control_ == ControlId::kSeekBackward,
                               scale);
      DrawDoubleChevronIcon(&g, seek_back_btn_rect_, -1, scale);

      DrawCircleButtonBackdrop(&g, play_pause_btn_rect_,
                               hovered_control_ == ControlId::kTogglePlay,
                               pressed_control_ == ControlId::kTogglePlay,
                               scale);
      DrawPlayPauseIcon(&g, play_pause_btn_rect_, playing_, scale);

      DrawCircleButtonBackdrop(&g, seek_fwd_btn_rect_,
                               hovered_control_ == ControlId::kSeekForward,
                               pressed_control_ == ControlId::kSeekForward,
                               scale);
      DrawDoubleChevronIcon(&g, seek_fwd_btn_rect_, 1, scale);

      DrawCircleButtonBackdrop(&g, mute_btn_rect_,
                               hovered_control_ == ControlId::kToggleMute,
                               pressed_control_ == ControlId::kToggleMute,
                               scale);
      DrawVolumeIcon(&g, mute_btn_rect_, muted_, scale);

      // 底部可点击进度条（常规 3dp，悬停/拖拽增厚到 5dp，已播放轻影琥珀色 #D4782A）
      const bool bar_emphasized = progress_hovered_ || seeking_drag_;
      const float track_h =
          static_cast<float>(ScaleDp(bar_emphasized ? 5.0 : 3.0, scale));
      const float track_x = static_cast<float>(progress_hit_rect_.left);
      const float track_w = static_cast<float>(progress_hit_rect_.right -
                                               progress_hit_rect_.left);
      const float track_cy =
          (progress_hit_rect_.top + progress_hit_rect_.bottom) * 0.5f;
      const float track_y = track_cy - track_h * 0.5f;

      if (track_w > 4.0f) {
        Gdiplus::GraphicsPath bg_track_path;
        AddRoundedRectPath(&bg_track_path,
                           Gdiplus::RectF(track_x, track_y, track_w, track_h),
                           track_h * 0.5f);
        Gdiplus::SolidBrush track_bg_brush(Gdiplus::Color(66, 255, 255, 255));
        g.FillPath(&track_bg_brush, &bg_track_path);

        const float active_w =
            static_cast<float>(track_w * progress_fraction);
        if (active_w >= 1.5f) {
          Gdiplus::GraphicsPath active_path;
          AddRoundedRectPath(
              &active_path,
              Gdiplus::RectF(track_x, track_y, std::max(track_h, active_w),
                             track_h),
              track_h * 0.5f);
          Gdiplus::SolidBrush amber_brush(Gdiplus::Color(255, 212, 120, 42));
          g.FillPath(&amber_brush, &active_path);
        }

        if (bar_emphasized) {
          const float thumb_r = static_cast<float>(4.8 * scale);
          const float thumb_cx =
              std::clamp(track_x + active_w, track_x, track_x + track_w);
          Gdiplus::SolidBrush thumb_brush(Gdiplus::Color(255, 238, 158, 86));
          g.FillEllipse(&thumb_brush, thumb_cx - thumb_r, track_cy - thumb_r,
                        thumb_r * 2.0f, thumb_r * 2.0f);
        }
      }

      // 右下角克制的斜向缩放抓手细线提示
      Gdiplus::Pen grip_pen(Gdiplus::Color(135, 255, 255, 255),
                            static_cast<float>(1.25 * scale));
      grip_pen.SetStartCap(Gdiplus::LineCapRound);
      grip_pen.SetEndCap(Gdiplus::LineCapRound);
      const float right_edge = static_cast<float>(width) -
                               static_cast<float>(4.5 * scale);
      const float bottom_edge = static_cast<float>(height) -
                                static_cast<float>(4.5 * scale);
      const float span1 = static_cast<float>(4.5 * scale);
      const float span2 = static_cast<float>(8.5 * scale);
      g.DrawLine(&grip_pen, right_edge - span1, bottom_edge, right_edge,
                 bottom_edge - span1);
      g.DrawLine(&grip_pen, right_edge - span2, bottom_edge, right_edge,
                 bottom_edge - span2);
    }

    g.Flush();
  }

  // UpdateLayeredWindow 要求预乘 Alpha；同时对全透明像素写入 alpha=1 保持命中层连续，
  // 防止第一次点击唤醒 HUD 时鼠标目标窗口在 frame 与 overlay 之间切换而吞掉双击。
  auto* pixels = static_cast<uint32_t*>(dib_bits_);
  const size_t total =
      static_cast<size_t>(width) * static_cast<size_t>(height);
  for (size_t i = 0; i < total; ++i) {
    const uint32_t px = pixels[i];
    const uint32_t a = (px >> 24) & 0xFFu;
    if (a == 0) {
      pixels[i] = 0x01000000u;
    } else if (a < 255u) {
      const uint32_t r = (((px >> 16) & 0xFFu) * a + 127u) / 255u;
      const uint32_t g_ch = (((px >> 8) & 0xFFu) * a + 127u) / 255u;
      const uint32_t b = ((px & 0xFFu) * a + 127u) / 255u;
      pixels[i] = (a << 24) | (r << 16) | (g_ch << 8) | b;
    }
  }

  POINT dst_pt{wnd_rect.left, wnd_rect.top};
  SIZE wnd_size{width, height};
  POINT src_pt{0, 0};
  BLENDFUNCTION blend{};
  blend.BlendOp = AC_SRC_OVER;
  blend.BlendFlags = 0;
  blend.SourceConstantAlpha = 255;
  blend.AlphaFormat = AC_SRC_ALPHA;

  HDC screen_dc = ::GetDC(nullptr);
  ::UpdateLayeredWindow(overlay_hwnd_, screen_dc, &dst_pt, &wnd_size, dib_dc_,
                        &src_pt, 0, &blend, ULW_ALPHA);
  ::ReleaseDC(nullptr, screen_dc);
}

LRESULT DesktopPipWindow::HitTestResizeBorder(HWND hwnd,
                                              POINT screen_pt,
                                              bool is_overlay) const {
  RECT rect{};
  if (!::GetWindowRect(hwnd, &rect)) {
    return HTCLIENT;
  }

  const double scale = GetScaleFactor();
  const int border = std::max(6, ScaleDp(8.0, scale));
  const int corner = std::max(10, ScaleDp(14.0, scale));

  const bool in_left =
      screen_pt.x >= rect.left && screen_pt.x < rect.left + border;
  const bool in_right =
      screen_pt.x < rect.right && screen_pt.x >= rect.right - border;
  const bool in_top =
      screen_pt.y >= rect.top && screen_pt.y < rect.top + border;
  const bool in_bottom =
      screen_pt.y < rect.bottom && screen_pt.y >= rect.bottom - border;

  if (!in_left && !in_right && !in_top && !in_bottom) {
    return HTCLIENT;
  }

  // 分层悬浮层在 8dp 外边缘返回 HTTRANSPARENT，让同线程下方的 frame_hwnd_ 接管原生等比缩放。
  if (is_overlay) {
    return HTTRANSPARENT;
  }

  const bool near_left = screen_pt.x < rect.left + corner;
  const bool near_right = screen_pt.x >= rect.right - corner;
  const bool near_top = screen_pt.y < rect.top + corner;
  const bool near_bottom = screen_pt.y >= rect.bottom - corner;

  if ((in_left && near_top) || (in_top && near_left)) {
    return HTTOPLEFT;
  }
  if ((in_right && near_top) || (in_top && near_right)) {
    return HTTOPRIGHT;
  }
  if ((in_left && near_bottom) || (in_bottom && near_left)) {
    return HTBOTTOMLEFT;
  }
  if ((in_right && near_bottom) || (in_bottom && near_right)) {
    return HTBOTTOMRIGHT;
  }
  if (in_left) {
    return HTLEFT;
  }
  if (in_right) {
    return HTRIGHT;
  }
  if (in_top) {
    return HTTOP;
  }
  return HTBOTTOM;
}

DesktopPipWindow::ControlId DesktopPipWindow::HitTestControl(
    POINT client_pt) const {
  if (!(controls_visible_ || !playing_ || seeking_drag_)) {
    return ControlId::kNone;
  }
  if (::PtInRect(&expand_btn_rect_, client_pt)) {
    return ControlId::kExpand;
  }
  if (::PtInRect(&close_btn_rect_, client_pt)) {
    return ControlId::kClose;
  }
  if (::PtInRect(&seek_back_btn_rect_, client_pt)) {
    return ControlId::kSeekBackward;
  }
  if (::PtInRect(&play_pause_btn_rect_, client_pt)) {
    return ControlId::kTogglePlay;
  }
  if (::PtInRect(&seek_fwd_btn_rect_, client_pt)) {
    return ControlId::kSeekForward;
  }
  if (::PtInRect(&mute_btn_rect_, client_pt)) {
    return ControlId::kToggleMute;
  }
  return ControlId::kNone;
}

bool DesktopPipWindow::HitTestProgress(POINT client_pt) const {
  if (!(controls_visible_ || !playing_ || seeking_drag_)) {
    return false;
  }
  return ::PtInRect(&progress_hit_rect_, client_pt) != FALSE;
}

double DesktopPipWindow::ComputeProgressFraction(int client_x) const {
  const int span = progress_hit_rect_.right - progress_hit_rect_.left;
  if (span <= 0) {
    return 0.0;
  }
  const double raw =
      static_cast<double>(client_x - progress_hit_rect_.left) /
      static_cast<double>(span);
  return std::clamp(raw, 0.0, 1.0);
}

void DesktopPipWindow::HandlePointerDown(HWND source_hwnd, POINT client_pt) {
  if (frame_hwnd_ && ::IsWindow(frame_hwnd_)) {
    ::SetForegroundWindow(frame_hwnd_);
    ::SetFocus(frame_hwnd_);
  }

  const bool was_hud_shown = controls_visible_ || !playing_ || seeking_drag_;
  ShowControlsAndResetTimer();

  if (was_hud_shown) {
    if (HitTestProgress(client_pt)) {
      seeking_drag_ = true;
      drag_seek_fraction_ = ComputeProgressFraction(client_pt.x);
      last_drag_seek_emit_tick_ = ::GetTickCount64();
      ::SetCapture(source_hwnd);
      RenderOverlay();
      EmitAction("seekFraction", drag_seek_fraction_);
      return;
    }

    const ControlId hit = HitTestControl(client_pt);
    if (hit != ControlId::kNone) {
      pressed_control_ = hit;
      hovered_control_ = hit;
      ::SetCapture(source_hwnd);
      RenderOverlay();
      return;
    }
  }

  // 空白画面按下：先记录起点，在鼠标移动超过拖拽阈值后再切入 HTCAPTION，
  // 从而避免 WM_NCLBUTTONDOWN 直接吞掉左键双击还原事件。
  pending_window_drag_ = true;
  drag_start_screen_pt_ = client_pt;
  ::ClientToScreen(source_hwnd, &drag_start_screen_pt_);
  ::SetCapture(source_hwnd);
}

void DesktopPipWindow::HandlePointerMove(HWND source_hwnd,
                                         WPARAM wparam,
                                         POINT client_pt) {
  POINT screen_pt = client_pt;
  ::ClientToScreen(source_hwnd, &screen_pt);
  if (screen_pt.x != last_mouse_screen_pt_.x ||
      screen_pt.y != last_mouse_screen_pt_.y) {
    last_mouse_screen_pt_ = screen_pt;
    ShowControlsAndResetTimer();
  }

  if (seeking_drag_) {
    if ((wparam & MK_LBUTTON) == 0) {
      seeking_drag_ = false;
      ::ReleaseCapture();
      RenderOverlay();
      return;
    }
    const double next_fraction = ComputeProgressFraction(client_pt.x);
    if (std::abs(next_fraction - drag_seek_fraction_) >= 0.002) {
      drag_seek_fraction_ = next_fraction;
      RenderOverlay();
      const ULONGLONG now = ::GetTickCount64();
      if (now - last_drag_seek_emit_tick_ >= 40) {
        last_drag_seek_emit_tick_ = now;
        EmitAction("seekFraction", drag_seek_fraction_);
      }
    }
    return;
  }

  if (pressed_control_ != ControlId::kNone) {
    const ControlId under_cursor = HitTestControl(client_pt);
    const ControlId next_hover =
        (under_cursor == pressed_control_) ? pressed_control_ : ControlId::kNone;
    if (next_hover != hovered_control_) {
      hovered_control_ = next_hover;
      RenderOverlay();
    }
    return;
  }

  if (pending_window_drag_) {
    if ((wparam & MK_LBUTTON) == 0) {
      pending_window_drag_ = false;
      ::ReleaseCapture();
    } else {
      const int threshold_x =
          std::max(4, ::GetSystemMetrics(SM_CXDRAG));
      const int threshold_y =
          std::max(4, ::GetSystemMetrics(SM_CYDRAG));
      if (std::abs(screen_pt.x - drag_start_screen_pt_.x) >= threshold_x ||
          std::abs(screen_pt.y - drag_start_screen_pt_.y) >= threshold_y) {
        pending_window_drag_ = false;
        ::ReleaseCapture();
        if (frame_hwnd_ && ::IsWindow(frame_hwnd_)) {
          ::SendMessageW(frame_hwnd_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
        }
        return;
      }
    }
  }

  const ControlId next_hover = HitTestControl(client_pt);
  const bool next_progress_hover =
      (next_hover == ControlId::kNone) && HitTestProgress(client_pt);
  if (next_hover != hovered_control_ ||
      next_progress_hover != progress_hovered_) {
    hovered_control_ = next_hover;
    progress_hovered_ = next_progress_hover;
    RenderOverlay();
  }
}

void DesktopPipWindow::HandlePointerUp(HWND /*source_hwnd*/, POINT client_pt) {
  if (seeking_drag_) {
    seeking_drag_ = false;
    drag_seek_fraction_ = ComputeProgressFraction(client_pt.x);
    ::ReleaseCapture();
    progress_hovered_ = HitTestProgress(client_pt);
    RenderOverlay();
    EmitAction("seekFraction", drag_seek_fraction_);
    return;
  }

  if (pressed_control_ != ControlId::kNone) {
    const ControlId target = pressed_control_;
    pressed_control_ = ControlId::kNone;
    ::ReleaseCapture();

    const ControlId released_on = HitTestControl(client_pt);
    hovered_control_ = released_on;
    RenderOverlay();

    if (released_on == target) {
      switch (target) {
        case ControlId::kExpand:
          EmitAction("expand");
          break;
        case ControlId::kClose:
          EmitAction("close");
          break;
        case ControlId::kSeekBackward:
          EmitAction("seekBackward");
          break;
        case ControlId::kTogglePlay:
          EmitAction("togglePlay");
          break;
        case ControlId::kSeekForward:
          EmitAction("seekForward");
          break;
        case ControlId::kToggleMute:
          EmitAction("toggleMute");
          break;
        case ControlId::kNone:
          break;
      }
    }
    return;
  }

  if (pending_window_drag_) {
    pending_window_drag_ = false;
    ::ReleaseCapture();
  }
}

void DesktopPipWindow::HandlePointerDoubleClick(HWND source_hwnd,
                                                POINT client_pt) {
  if (pending_window_drag_) {
    pending_window_drag_ = false;
    ::ReleaseCapture();
  }

  // 双击落在按钮或进度条上时按连续点击处理（例如连点快进 10 秒），仅空白视频区触发还原主窗口。
  if (HitTestProgress(client_pt) ||
      HitTestControl(client_pt) != ControlId::kNone) {
    HandlePointerDown(source_hwnd, client_pt);
    return;
  }

  EmitAction("expand");
}

void DesktopPipWindow::HandleMouseWheel(WPARAM wparam) {
  const int wheel_delta = GET_WHEEL_DELTA_WPARAM(wparam);
  if (wheel_delta == 0) {
    return;
  }
  ShowControlsAndResetTimer();
  const double delta =
      (static_cast<double>(wheel_delta) / static_cast<double>(WHEEL_DELTA)) *
      0.05;
  EmitAction("volumeDelta", delta);
}

bool DesktopPipWindow::HandleKeyDown(WPARAM wparam, LPARAM lparam) {
  const bool is_repeat = (lparam & 0x40000000) != 0;

  switch (wparam) {
    case VK_SPACE:
    case 'K':
      if (!is_repeat) {
        ShowControlsAndResetTimer();
        EmitAction("togglePlay");
      }
      return true;
    case VK_LEFT:
      ShowControlsAndResetTimer();
      EmitAction("seekBackward");
      return true;
    case VK_RIGHT:
      ShowControlsAndResetTimer();
      EmitAction("seekForward");
      return true;
    case VK_UP:
      ShowControlsAndResetTimer();
      EmitAction("volumeDelta", 0.05);
      return true;
    case VK_DOWN:
      ShowControlsAndResetTimer();
      EmitAction("volumeDelta", -0.05);
      return true;
    case 'M':
      if (!is_repeat) {
        ShowControlsAndResetTimer();
        EmitAction("toggleMute");
      }
      return true;
    case 'F':
    case VK_RETURN:
      if (!is_repeat) {
        EmitAction("expand");
      }
      return true;
    case VK_ESCAPE:
      if (!is_repeat) {
        EmitAction("close");
      }
      return true;
    default:
      return false;
  }
}

void DesktopPipWindow::ShowControlsAndResetTimer() {
  const bool was_visible = controls_visible_;
  controls_visible_ = true;
  if (frame_hwnd_ && ::IsWindow(frame_hwnd_)) {
    ::SetTimer(frame_hwnd_, kHudAutoHideTimerId, kHudAutoHideDelayMs, nullptr);
    ::SetTimer(frame_hwnd_, kCursorWatchTimerId, kCursorWatchIntervalMs,
               nullptr);
  }
  if (!was_visible) {
    RenderOverlay();
  }
}

void DesktopPipWindow::StopHudTimers() {
  if (frame_hwnd_ && ::IsWindow(frame_hwnd_)) {
    ::KillTimer(frame_hwnd_, kHudAutoHideTimerId);
    ::KillTimer(frame_hwnd_, kCursorWatchTimerId);
  }
}

void DesktopPipWindow::OnTimer(UINT_PTR timer_id) {
  if (timer_id == kCursorWatchTimerId) {
    if (!IsVisible()) {
      StopHudTimers();
      return;
    }
    if (seeking_drag_ || pressed_control_ != ControlId::kNone) {
      return;
    }
    POINT cursor{};
    RECT wnd_rect{};
    if (::GetCursorPos(&cursor) && ::GetWindowRect(frame_hwnd_, &wnd_rect) &&
        !::PtInRect(&wnd_rect, cursor)) {
      const bool had_hover =
          (hovered_control_ != ControlId::kNone) || progress_hovered_;
      hovered_control_ = ControlId::kNone;
      progress_hovered_ = false;
      if (playing_) {
        controls_visible_ = false;
        StopHudTimers();
        RenderOverlay();
      } else if (had_hover) {
        RenderOverlay();
      }
    }
    return;
  }

  if (timer_id == kHudAutoHideTimerId) {
    if (playing_ && !seeking_drag_ && pressed_control_ == ControlId::kNone) {
      controls_visible_ = false;
      hovered_control_ = ControlId::kNone;
      progress_hovered_ = false;
      StopHudTimers();
      RenderOverlay();
    }
  }
}

void DesktopPipWindow::EmitAction(const char* action,
                                  std::optional<double> value) {
  if (action_callback_) {
    action_callback_(DesktopPipAction{action, value});
  }
}

// static
LRESULT CALLBACK DesktopPipWindow::FrameWndProc(HWND hwnd,
                                                UINT message,
                                                WPARAM wparam,
                                                LPARAM lparam) noexcept {
  DesktopPipWindow* self = nullptr;
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    self = static_cast<DesktopPipWindow*>(cs->lpCreateParams);
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    self->frame_hwnd_ = hwnd;
  } else {
    self = reinterpret_cast<DesktopPipWindow*>(
        ::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  }

  if (self) {
    return self->HandleFrameMessage(hwnd, message, wparam, lparam);
  }
  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

// static
LRESULT CALLBACK DesktopPipWindow::OverlayWndProc(HWND hwnd,
                                                  UINT message,
                                                  WPARAM wparam,
                                                  LPARAM lparam) noexcept {
  DesktopPipWindow* self = nullptr;
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    self = static_cast<DesktopPipWindow*>(cs->lpCreateParams);
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    self->overlay_hwnd_ = hwnd;
  } else {
    self = reinterpret_cast<DesktopPipWindow*>(
        ::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  }

  if (self) {
    return self->HandleOverlayMessage(hwnd, message, wparam, lparam);
  }
  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

LRESULT DesktopPipWindow::HandleFrameMessage(HWND hwnd,
                                             UINT message,
                                             WPARAM wparam,
                                             LPARAM lparam) noexcept {
  switch (message) {
    case WM_NCCALCSIZE:
      if (wparam == TRUE) {
        return 0;
      }
      break;

    case WM_NCHITTEST: {
      const POINT pt{ExtractXParam(lparam), ExtractYParam(lparam)};
      return HitTestResizeBorder(hwnd, pt, false);
    }

    case WM_GETMINMAXINFO: {
      auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
      const SIZE min_size = ComputeMinTrackSize(GetScaleFactor());
      mmi->ptMinTrackSize.x = min_size.cx;
      mmi->ptMinTrackSize.y = min_size.cy;
      return 0;
    }

    case WM_SIZING: {
      auto* rect = reinterpret_cast<RECT*>(lparam);
      const double ratio = NormalizeAspectRatio(aspect_ratio_);
      const SIZE min_size = ComputeMinTrackSize(GetScaleFactor());

      int w = std::max<int>(min_size.cx, rect->right - rect->left);
      int h = std::max<int>(min_size.cy, rect->bottom - rect->top);

      if (wparam == WMSZ_TOP || wparam == WMSZ_BOTTOM) {
        w = std::max<int>(min_size.cx, static_cast<int>(std::lround(h * ratio)));
        h = std::max<int>(min_size.cy, static_cast<int>(std::lround(w / ratio)));
      } else {
        h = std::max<int>(min_size.cy, static_cast<int>(std::lround(w / ratio)));
        w = std::max<int>(min_size.cx, static_cast<int>(std::lround(h * ratio)));
      }

      switch (wparam) {
        case WMSZ_LEFT:
          rect->left = rect->right - w;
          rect->bottom = rect->top + h;
          break;
        case WMSZ_RIGHT:
          rect->right = rect->left + w;
          rect->bottom = rect->top + h;
          break;
        case WMSZ_TOP:
          rect->top = rect->bottom - h;
          rect->right = rect->left + w;
          break;
        case WMSZ_BOTTOM:
          rect->bottom = rect->top + h;
          rect->right = rect->left + w;
          break;
        case WMSZ_TOPLEFT:
          rect->left = rect->right - w;
          rect->top = rect->bottom - h;
          break;
        case WMSZ_TOPRIGHT:
          rect->right = rect->left + w;
          rect->top = rect->bottom - h;
          break;
        case WMSZ_BOTTOMLEFT:
          rect->left = rect->right - w;
          rect->bottom = rect->top + h;
          break;
        case WMSZ_BOTTOMRIGHT:
        default:
          rect->right = rect->left + w;
          rect->bottom = rect->top + h;
          break;
      }
      return TRUE;
    }

    case WM_ENTERSIZEMOVE:
      in_user_sizemove_ = true;
      return 0;

    case WM_EXITSIZEMOVE: {
      in_user_sizemove_ = false;
      RECT r{};
      if (::GetWindowRect(hwnd, &r)) {
        saved_x_ = r.left;
        saved_y_ = r.top;
        saved_width_ = r.right - r.left;
        has_saved_bounds_ = true;
      }
      SyncOverlayBounds();
      RenderOverlay();
      return 0;
    }

    case WM_MOVE: {
      if (in_user_sizemove_ && !in_programmatic_bounds_change_) {
        RECT r{};
        if (::GetWindowRect(hwnd, &r)) {
          saved_x_ = r.left;
          saved_y_ = r.top;
          saved_width_ = r.right - r.left;
          has_saved_bounds_ = true;
        }
      }
      SyncOverlayBounds();
      return 0;
    }

    case WM_SIZE: {
      if (in_user_sizemove_ && !in_programmatic_bounds_change_) {
        RECT r{};
        if (::GetWindowRect(hwnd, &r)) {
          saved_x_ = r.left;
          saved_y_ = r.top;
          saved_width_ = r.right - r.left;
          has_saved_bounds_ = true;
        }
      }
      ResizeVideoChild();
      SyncOverlayBounds();
      if (IsVisible()) {
        RenderOverlay();
      }
      return 0;
    }

    case WM_DPICHANGED: {
      auto* suggested = reinterpret_cast<RECT*>(lparam);
      const double ratio = NormalizeAspectRatio(aspect_ratio_);
      const int w = suggested->right - suggested->left;
      const int h = static_cast<int>(std::lround(w / ratio));
      in_programmatic_bounds_change_ = true;
      ::SetWindowPos(hwnd, nullptr, suggested->left, suggested->top, w, h,
                     SWP_NOZORDER | SWP_NOACTIVATE);
      in_programmatic_bounds_change_ = false;
      ResizeVideoChild();
      SyncOverlayBounds();
      if (IsVisible()) {
        RenderOverlay();
      }
      return 0;
    }

    case WM_ERASEBKGND: {
      HDC hdc = reinterpret_cast<HDC>(wparam);
      RECT client{};
      ::GetClientRect(hwnd, &client);
      ::FillRect(hdc, &client, bg_brush_);
      return 1;
    }

    case WM_CTLCOLORSTATIC: {
      HDC hdc = reinterpret_cast<HDC>(wparam);
      ::SetBkColor(hdc, kPipBackgroundColor);
      return reinterpret_cast<LRESULT>(bg_brush_);
    }

    case WM_LBUTTONDOWN:
      HandlePointerDown(hwnd, POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_MOUSEMOVE:
      HandlePointerMove(hwnd, wparam,
                        POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_LBUTTONUP:
      HandlePointerUp(hwnd, POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_LBUTTONDBLCLK:
      HandlePointerDoubleClick(
          hwnd, POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_MOUSEWHEEL:
      HandleMouseWheel(wparam);
      return 0;

    case WM_KEYDOWN:
      if (HandleKeyDown(wparam, lparam)) {
        return 0;
      }
      break;

    case WM_TIMER:
      OnTimer(static_cast<UINT_PTR>(wparam));
      return 0;

    case WM_CLOSE:
      // 拦截 Alt+F4，仅通知 Dart 关闭小窗而不销毁 HWND，避免 libmpv 句柄悬空。
      if (!allow_destroy_) {
        EmitAction("close");
        return 0;
      }
      break;

    case WM_DESTROY:
      frame_hwnd_ = nullptr;
      video_hwnd_ = nullptr;
      return 0;
  }

  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

LRESULT DesktopPipWindow::HandleOverlayMessage(HWND hwnd,
                                               UINT message,
                                               WPARAM wparam,
                                               LPARAM lparam) noexcept {
  switch (message) {
    case WM_NCHITTEST: {
      const POINT pt{ExtractXParam(lparam), ExtractYParam(lparam)};
      return HitTestResizeBorder(hwnd, pt, true);
    }

    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;

    case WM_SETCURSOR:
      if (LOWORD(lparam) == HTCLIENT) {
        const bool interactive =
            (hovered_control_ != ControlId::kNone) || progress_hovered_ ||
            seeking_drag_;
        ::SetCursor(::LoadCursorW(nullptr, interactive ? IDC_HAND : IDC_ARROW));
        return TRUE;
      }
      break;

    case WM_LBUTTONDOWN:
      HandlePointerDown(hwnd, POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_MOUSEMOVE:
      HandlePointerMove(hwnd, wparam,
                        POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_LBUTTONUP:
      HandlePointerUp(hwnd, POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_LBUTTONDBLCLK:
      HandlePointerDoubleClick(
          hwnd, POINT{ExtractXParam(lparam), ExtractYParam(lparam)});
      return 0;

    case WM_CAPTURECHANGED:
      pending_window_drag_ = false;
      seeking_drag_ = false;
      if (pressed_control_ != ControlId::kNone) {
        pressed_control_ = ControlId::kNone;
        RenderOverlay();
      }
      return 0;

    case WM_MOUSEWHEEL:
      HandleMouseWheel(wparam);
      return 0;

    case WM_KEYDOWN:
      if (HandleKeyDown(wparam, lparam)) {
        return 0;
      }
      break;

    case WM_CLOSE:
      if (!allow_destroy_) {
        EmitAction("close");
        return 0;
      }
      break;

    case WM_DESTROY:
      overlay_hwnd_ = nullptr;
      return 0;
  }

  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}
