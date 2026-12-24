// 桌面置顶视频小窗与 GDI+ 分层透明 HUD 控制层声明。
// 由 DesktopShellPlugin 在主线程创建并持有，管理无 owner 的顶层视频宿主窗口、
// 供 libmpv 渲染绑定的子窗口以及逐像素透明悬浮控制层；小窗隐藏时不销毁句柄，
// 仅在进程退出阶段统一释放 HWND，防止解码器异步解绑期间出现悬空窗口句柄。

#ifndef RUNNER_DESKTOP_PIP_WINDOW_H_
#define RUNNER_DESKTOP_PIP_WINDOW_H_

#include <windows.h>

#include <cstdint>
#include <functional>
#include <optional>
#include <string>

// 小窗向宿主插件上报的用户交互事件。
struct DesktopPipAction {
  std::string action;
  std::optional<double> value;
};

// 独立桌面置顶视频小窗，承载 libmpv 硬件输出子窗口与分层透明 HUD。
class DesktopPipWindow {
 public:
  using ActionCallback = std::function<void(const DesktopPipAction&)>;

  // 绑定主窗口句柄（仅用于首次定位参考显示器，不作为小窗 owner）与交互回调。
  DesktopPipWindow(HWND main_hwnd, ActionCallback action_callback);
  ~DesktopPipWindow();

  DesktopPipWindow(const DesktopPipWindow&) = delete;
  DesktopPipWindow& operator=(const DesktopPipWindow&) = delete;

  // 创建（若尚未初始化）并显示置顶小窗，按比例与记忆位置布局并刷新 HUD。
  // 创建失败时返回 false，调用方应通过 video_hwnd() 判空兜底。
  bool Show(double aspect_ratio,
            const std::wstring& title,
            bool playing,
            bool muted,
            int64_t position_ms,
            int64_t duration_ms);

  // 隐藏小窗与悬浮控制层并停止 HUD 定时器，但保留底层 HWND 供后续复用。
  void Hide();

  // 同步外部播放进度、状态与画面比例；仅在小窗可见且视觉状态变化时重绘 HUD。
  void UpdatePlaybackState(bool playing,
                           bool muted,
                           const std::wstring& title,
                           int64_t position_ms,
                           int64_t duration_ms,
                           double aspect_ratio);

  // 应用退出阶段彻底销毁小窗句柄与离屏位图缓存，调用后不可再显示。
  void Shutdown();

  // 返回供 libmpv wid 绑定的视频渲染子窗口句柄；若尚未创建则先行初始化。
  HWND video_hwnd();

  // 返回小窗当前是否处于可见状态。
  bool IsVisible() const;

 private:
  enum class ControlId {
    kNone = 0,
    kExpand,
    kClose,
    kSeekBackward,
    kTogglePlay,
    kSeekForward,
    kToggleMute,
  };

  static LRESULT CALLBACK FrameWndProc(HWND hwnd,
                                       UINT message,
                                       WPARAM wparam,
                                       LPARAM lparam) noexcept;
  static LRESULT CALLBACK OverlayWndProc(HWND hwnd,
                                         UINT message,
                                         WPARAM wparam,
                                         LPARAM lparam) noexcept;

  LRESULT HandleFrameMessage(HWND hwnd,
                             UINT message,
                             WPARAM wparam,
                             LPARAM lparam) noexcept;
  LRESULT HandleOverlayMessage(HWND hwnd,
                               UINT message,
                               WPARAM wparam,
                               LPARAM lparam) noexcept;

  // 惰性注册窗口类并创建三层窗口句柄。
  bool EnsureCreated();

  // 计算首次或记忆恢复时的目标窗口矩形，确保完整落在对应显示器工作区内。
  RECT ComputeTargetBounds(double aspect_ratio) const;

  // 获取小窗当前 DPI 缩放倍率（以 96 DPI 为 1.0）。
  double GetScaleFactor() const;

  // 根据当前比例与 DPI 计算等比缩放允许的最小宽高（物理像素）。
  SIZE ComputeMinTrackSize(double scale) const;

  // 同步视频子窗口铺满客户区，并令分层控制层严格贴合宿主窗口屏幕坐标。
  void ResizeVideoChild();
  void SyncOverlayBounds();

  // 重新布局按钮与进度条热区，使用 GDI+ 绘制预乘 ARGB 位图并提交到分层窗口。
  void UpdateControlLayout(int width, int height, double scale);
  bool EnsureDibBuffer(int width, int height);
  void ReleaseDibBuffer();
  void RenderOverlay();

  // 命中测试与鼠标键盘消息共享处理。
  LRESULT HitTestResizeBorder(HWND hwnd, POINT screen_pt, bool is_overlay) const;
  ControlId HitTestControl(POINT client_pt) const;
  bool HitTestProgress(POINT client_pt) const;
  double ComputeProgressFraction(int client_x) const;

  void HandlePointerDown(HWND source_hwnd, POINT client_pt);
  void HandlePointerMove(HWND source_hwnd, WPARAM wparam, POINT client_pt);
  void HandlePointerUp(HWND source_hwnd, POINT client_pt);
  void HandlePointerDoubleClick(HWND source_hwnd, POINT client_pt);
  void HandleMouseWheel(WPARAM wparam);
  bool HandleKeyDown(WPARAM wparam, LPARAM lparam);

  // 唤醒 HUD 并重置 2.2s 自动隐藏定时器与游标离窗巡检定时器。
  void ShowControlsAndResetTimer();
  void StopHudTimers();
  void OnTimer(UINT_PTR timer_id);

  void EmitAction(const char* action,
                  std::optional<double> value = std::nullopt);

  HWND main_hwnd_ = nullptr;
  ActionCallback action_callback_;

  HWND frame_hwnd_ = nullptr;
  HWND video_hwnd_ = nullptr;
  HWND overlay_hwnd_ = nullptr;
  HBRUSH bg_brush_ = nullptr;

  HDC dib_dc_ = nullptr;
  HBITMAP dib_bitmap_ = nullptr;
  HGDIOBJ dib_old_bitmap_ = nullptr;
  void* dib_bits_ = nullptr;
  int dib_width_ = 0;
  int dib_height_ = 0;

  double aspect_ratio_ = 16.0 / 9.0;
  std::wstring title_;
  bool playing_ = false;
  bool muted_ = false;
  int64_t position_ms_ = 0;
  int64_t duration_ms_ = 0;

  bool has_saved_bounds_ = false;
  int saved_x_ = 0;
  int saved_y_ = 0;
  int saved_width_ = 0;
  bool in_programmatic_bounds_change_ = false;
  bool in_user_sizemove_ = false;
  bool allow_destroy_ = false;

  bool controls_visible_ = true;
  ControlId hovered_control_ = ControlId::kNone;
  ControlId pressed_control_ = ControlId::kNone;
  bool progress_hovered_ = false;
  bool seeking_drag_ = false;
  double drag_seek_fraction_ = 0.0;
  ULONGLONG last_drag_seek_emit_tick_ = 0;

  bool pending_window_drag_ = false;
  POINT drag_start_screen_pt_{0, 0};
  POINT last_mouse_screen_pt_{-32768, -32768};

  RECT expand_btn_rect_{0, 0, 0, 0};
  RECT close_btn_rect_{0, 0, 0, 0};
  RECT seek_back_btn_rect_{0, 0, 0, 0};
  RECT play_pause_btn_rect_{0, 0, 0, 0};
  RECT seek_fwd_btn_rect_{0, 0, 0, 0};
  RECT mute_btn_rect_{0, 0, 0, 0};
  RECT progress_hit_rect_{0, 0, 0, 0};
  int last_rendered_progress_px_ = -1;
};

#endif  // RUNNER_DESKTOP_PIP_WINDOW_H_
