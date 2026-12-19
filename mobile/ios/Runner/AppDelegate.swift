// iOS 应用宿主入口与播放器原生设备控制插件，配合 SceneDelegate 与 Flutter 3.41 隐式引擎生命周期协作。
// 启动时配置媒体播放音频会话，并在隐式引擎初始化后注册 com.luma.luma/player_controls 通道；
// 所有 UIWindow、UIScreen 与 MPVolumeView 访问均限制在主线程执行，应用失活或引擎卸载时恢复系统亮度并清理隐藏控件。
import AVFoundation
import Flutter
import MediaPlayer
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// 应用启动时配置媒体播放音频会话，确保物理静音键开启时视频仍能正常发声。
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    configureAudioSession()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// 在 Flutter 隐式引擎就绪后注册第三方插件与播放器设备控制通道。
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "LumaPlayerControlsPlugin"
    ) {
      LumaPlayerControlsPlugin.register(with: registrar)
    }
  }

  private func configureAudioSession() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .moviePlayback)
      try session.setActive(true)
    } catch {
      // 音频会话激活失败时不阻断应用启动，播放器启动后可由底层再次激活。
    }
  }
}

/// 播放器原生音量与屏幕亮度控制插件，与 Dart 端 MethodChannelPlayerDeviceControls 保持方法契约一致。
public final class LumaPlayerControlsPlugin: NSObject, FlutterPlugin {
  private static let channelName = "com.luma.luma/player_controls"
  private static let minBrightness: Double = 0.05
  private static let maxBrightness: Double = 1.0

  private var originalBrightness: CGFloat?
  private var volumeView: MPVolumeView?
  private var notificationObservers: [NSObjectProtocol] = []

  /// 将播放器设备控制通道绑定到指定的 Flutter 插件注册器。
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = LumaPlayerControlsPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  /// 初始化插件并监听应用失活与退出通知，确保及时恢复系统亮度并移除隐藏音量控件。
  public override init() {
    super.init()
    let center = NotificationCenter.default
    let notifications: [Notification.Name] = [
      UIApplication.willResignActiveNotification,
      UIApplication.willTerminateNotification,
    ]
    for name in notifications {
      let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        self?.cleanupResourcesOnMain()
      }
      notificationObservers.append(token)
    }
  }

  deinit {
    removeNotificationObservers()
    let hiddenVolumeView = volumeView
    let savedBrightness = originalBrightness
    if hiddenVolumeView != nil || savedBrightness != nil {
      let cleanup = {
        hiddenVolumeView?.removeFromSuperview()
        if let brightness = savedBrightness {
          LumaPlayerControlsPlugin.currentActiveScreen()?.brightness = brightness
        }
      }
      if Thread.isMainThread {
        cleanup()
      } else {
        DispatchQueue.main.async(execute: cleanup)
      }
    }
  }

  /// 引擎卸载时注销通知并清理遗留的亮度覆写与隐藏 MPVolumeView。
  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    removeNotificationObservers()
    runOnMain { [weak self] in
      self?.cleanupResourcesOnMain()
    }
  }

  /// 分发来自 Dart 端的播放器设备控制调用（getState / setBrightness / restoreBrightness / setVolume）。
  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getState":
      runOnMain { [weak self] in
        guard let self = self else {
          result(nil)
          return
        }
        result(self.readStateOnMain())
      }
    case "setBrightness":
      guard let value = LumaPlayerControlsPlugin.extractNumericArgument(
        from: call.arguments,
        key: "value"
      ) else {
        result(false)
        return
      }
      runOnMain { [weak self] in
        guard let self = self else {
          result(false)
          return
        }
        result(self.setBrightnessOnMain(value))
      }
    case "restoreBrightness":
      runOnMain { [weak self] in
        self?.restoreBrightnessOnMain()
        self?.detachVolumeViewOnMain()
        result(nil)
      }
    case "setVolume":
      guard let value = LumaPlayerControlsPlugin.extractNumericArgument(
        from: call.arguments,
        key: "value"
      ) else {
        result(false)
        return
      }
      runOnMain { [weak self] in
        guard let self = self else {
          result(false)
          return
        }
        result(self.setVolumeOnMain(value))
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func readStateOnMain() -> [String: Any] {
    let rawVolume = Double(AVAudioSession.sharedInstance().outputVolume)
    let volume = LumaPlayerControlsPlugin.clamp(rawVolume, minValue: 0.0, maxValue: 1.0)
    let screen = LumaPlayerControlsPlugin.currentActiveScreen()
    let brightness = LumaPlayerControlsPlugin.clamp(
      Double(screen?.brightness ?? 0.5),
      minValue: LumaPlayerControlsPlugin.minBrightness,
      maxValue: LumaPlayerControlsPlugin.maxBrightness
    )
    return [
      "volume": volume,
      "brightness": brightness,
      "volumeAvailable": true,
      "brightnessAvailable": true,
    ]
  }

  private func setBrightnessOnMain(_ value: Double) -> Bool {
    guard let screen = LumaPlayerControlsPlugin.currentActiveScreen() else {
      return false
    }
    if originalBrightness == nil {
      originalBrightness = screen.brightness
    }
    let clamped = LumaPlayerControlsPlugin.clamp(
      value,
      minValue: LumaPlayerControlsPlugin.minBrightness,
      maxValue: LumaPlayerControlsPlugin.maxBrightness
    )
    screen.brightness = CGFloat(clamped)
    return true
  }

  private func restoreBrightnessOnMain() {
    guard let saved = originalBrightness else { return }
    originalBrightness = nil
    LumaPlayerControlsPlugin.currentActiveScreen()?.brightness = saved
  }

  private func setVolumeOnMain(_ value: Double) -> Bool {
    guard let window = LumaPlayerControlsPlugin.currentActiveKeyWindow() else {
      return false
    }
    let targetView = ensureVolumeViewOnMain(in: window)
    guard let slider = LumaPlayerControlsPlugin.findVolumeSlider(in: targetView) else {
      return false
    }
    let clamped = Float(LumaPlayerControlsPlugin.clamp(value, minValue: 0.0, maxValue: 1.0))
    slider.setValue(clamped, animated: false)
    slider.sendActions(for: .valueChanged)
    return true
  }

  /// 将不可见的 MPVolumeView 挂载到当前 keyWindow 视口外，以驱动系统媒体音量滑块。
  private func ensureVolumeViewOnMain(in window: UIWindow) -> MPVolumeView {
    let targetView: MPVolumeView
    if let existing = volumeView {
      targetView = existing
    } else {
      let created = MPVolumeView(
        frame: CGRect(x: -1000, y: -1000, width: 100, height: 44)
      )
      created.alpha = 0.01
      created.showsVolumeSlider = true
      created.isUserInteractionEnabled = false
      volumeView = created
      targetView = created
    }
    if targetView.superview !== window {
      targetView.removeFromSuperview()
      window.addSubview(targetView)
      targetView.layoutIfNeeded()
    }
    return targetView
  }

  private func detachVolumeViewOnMain() {
    volumeView?.removeFromSuperview()
    volumeView = nil
  }

  private func cleanupResourcesOnMain() {
    restoreBrightnessOnMain()
    detachVolumeViewOnMain()
  }

  private func removeNotificationObservers() {
    let center = NotificationCenter.default
    for observer in notificationObservers {
      center.removeObserver(observer)
    }
    notificationObservers.removeAll()
  }

  private func runOnMain(_ work: @escaping () -> Void) {
    if Thread.isMainThread {
      work()
    } else {
      DispatchQueue.main.async(execute: work)
    }
  }

  private static func extractNumericArgument(from arguments: Any?, key: String) -> Double? {
    guard let map = arguments as? [String: Any],
          let rawValue = map[key],
          !(rawValue is Bool)
    else {
      return nil
    }
    let parsed: Double?
    if let number = rawValue as? NSNumber {
      parsed = number.doubleValue
    } else if let doubleValue = rawValue as? Double {
      parsed = doubleValue
    } else {
      parsed = nil
    }
    guard let value = parsed, value.isFinite else {
      return nil
    }
    return value
  }

  private static func clamp(_ value: Double, minValue: Double, maxValue: Double) -> Double {
    guard value.isFinite else { return minValue }
    return min(max(value, minValue), maxValue)
  }

  private static func activeWindowScene() -> UIWindowScene? {
    let windowScenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
    if let foregroundActive = windowScenes.first(where: {
      $0.activationState == .foregroundActive
    }) {
      return foregroundActive
    }
    return windowScenes.first(where: {
      $0.activationState == .foregroundInactive
    }) ?? windowScenes.first
  }

  private static func currentActiveKeyWindow() -> UIWindow? {
    guard let scene = activeWindowScene() else { return nil }
    if #available(iOS 15.0, *) {
      if let keyWindow = scene.keyWindow {
        return keyWindow
      }
    }
    return scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
  }

  private static func currentActiveScreen() -> UIScreen? {
    if let scene = activeWindowScene() {
      return scene.screen
    }
    if #available(iOS 16.0, *) {
      return nil
    }
    return UIScreen.main
  }

  private static func findVolumeSlider(in view: UIView) -> UISlider? {
    for subview in view.subviews {
      if let slider = subview as? UISlider {
        return slider
      }
      if let nested = findVolumeSlider(in: subview) {
        return nested
      }
    }
    return nil
  }
}
