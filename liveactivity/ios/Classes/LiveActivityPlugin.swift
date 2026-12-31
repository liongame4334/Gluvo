import ActivityKit
import Flutter
import UIKit

public class LiveActivityPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "liveactivity", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(LiveActivityPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "setIcon" {
      let name = call.arguments as? String
      let app = UIApplication.shared
      if app.supportsAlternateIcons && app.alternateIconName != name {
        app.setAlternateIconName(name) { error in result(error?.localizedDescription) }
      } else {
        result(nil)
      }
      return
    }
    guard #available(iOS 16.1, *) else {
      result("Kilit ekranı göstergesi için iOS 16.1 veya üstü gerekli.")
      return
    }
    switch call.method {
    case "update":
      let args = call.arguments as? [String: Any] ?? [:]
      Task { @MainActor in
        result(await GlucoseActivity.update(args))
      }
    case "end":
      Task { @MainActor in
        await GlucoseActivity.end()
        result(nil)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

@available(iOS 16.1, *)
enum GlucoseActivity {
  @MainActor
  static func update(_ a: [String: Any]) async -> String? {
    let ms = (a["timeMs"] as? NSNumber)?.doubleValue ?? 0
    let state = GlucoseAttributes.ContentState(
      value: a["value"] as? String ?? "---",
      unit: a["unit"] as? String ?? "",
      angle: (a["angle"] as? NSNumber)?.doubleValue ?? 0,
      delta: a["delta"] as? String ?? "",
      time: Date(timeIntervalSince1970: ms / 1000),
      level: (a["level"] as? NSNumber)?.intValue ?? 0,
      low: (a["low"] as? NSNumber)?.doubleValue ?? 70,
      high: (a["high"] as? NSNumber)?.doubleValue ?? 180,
      xs: (a["xs"] as? [NSNumber] ?? []).map { $0.doubleValue },
      ys: (a["ys"] as? [NSNumber] ?? []).map { $0.doubleValue })

    let foreground = UIApplication.shared.applicationState == .active
    let running = Activity<GlucoseAttributes>.activities.first { $0.activityState == .active }
    if let current = running {
      // iOS etkinliği en çok 8 saat açık tutar; uygulama öndeyken yenile.
      let old = Date().timeIntervalSince(current.attributes.started) > 30 * 60
      if !(foreground && old) {
        await current.update(using: state)
        return nil
      }
    }
    if !foreground {
      return "Gösterge kapanmış. Yeniden başlaması için uygulamayı bir kez açın."
    }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      return "iPhone Ayarlar > Gluvo > Canlı Etkinlikler kapalı."
    }
    await end()
    do {
      _ = try Activity.request(
        attributes: GlucoseAttributes(started: Date()), contentState: state, pushType: nil)
      return nil
    } catch {
      return "Gösterge başlatılamadı: \(error.localizedDescription)"
    }
  }

  static func end() async {
    for activity in Activity<GlucoseAttributes>.activities {
      await activity.end(using: nil, dismissalPolicy: .immediate)
    }
  }
}
