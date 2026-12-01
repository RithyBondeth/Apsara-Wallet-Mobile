import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "OcrPlugin") {
      OcrPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HomeWidget") {
      let channel = FlutterMethodChannel(name: "apsara/home_widget", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "updateDisplay" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let payload = call.arguments as? [String: Any]
        let snapshot: QuickAddSnapshot?
        if let label = payload?["label"] as? String, let amount = payload?["amount"] as? String {
          let expiresAt = (payload?["expiresAt"] as? NSNumber)?.int64Value
          snapshot = QuickAddSnapshot(label: label, amount: amount, expiresAt: expiresAt)
        } else {
          snapshot = nil
        }
        do {
          try QuickAddSnapshot.write(snapshot)
          WidgetCenter.shared.reloadTimelines(ofKind: "QuickAddWidget")
          result(nil)
        } catch {
          result(FlutterError(code: "widget_storage", message: "Unable to update the Home Screen widget.", details: nil))
        }
      }
    }
  }
}
