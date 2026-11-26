import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let captureLocation = CaptureLocationReader()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CaptureLocation") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "kahoy_scan/capture_location", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [captureLocation] call, result in
      switch call.method {
      case "requestPermission": captureLocation.requestPermission(result)
      case "prepare": captureLocation.prepare(); result(nil)
      case "read":
        let arguments = call.arguments as? [String: Any]
        captureLocation.read(result, atShutter: arguments?["atShutter"] as? Bool == true)
      case "cancel": captureLocation.finish(); result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }
}

private final class CaptureLocationReader: NSObject, CLLocationManagerDelegate {
  private lazy var manager: CLLocationManager = {
    let manager = CLLocationManager()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
    return manager
  }()
  private var permissionResult: FlutterResult?
  private var readResult: FlutterResult?
  private var readingAtShutter = false
  private var bestFix: CLLocation?
  private var timeout: Timer?

  private var canRead: Bool {
    let status = manager.authorizationStatus
    return (status == .authorizedWhenInUse || status == .authorizedAlways)
      && manager.accuracyAuthorization == .fullAccuracy
  }

  func requestPermission(_ result: @escaping FlutterResult) {
    if manager.authorizationStatus == .notDetermined, permissionResult == nil {
      permissionResult = result
      manager.requestWhenInUseAuthorization()
    } else {
      result(canRead)
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if manager.authorizationStatus != .notDetermined, let result = permissionResult {
      permissionResult = nil
      result(canRead)
    }
    if !canRead { finish() }
  }

  func read(_ result: @escaping FlutterResult, atShutter: Bool) {
    guard canRead, readResult == nil else {
      result(nil)
      return
    }
    readResult = result
    readingAtShutter = atShutter
    startUpdates(for: atShutter ? 12 : 60)
    if let fix = manager.location, isFresh(fix) { consider(fix) }
  }

  func prepare() {
    if canRead, readResult == nil { startUpdates(for: 120) }
  }

  private func startUpdates(for seconds: TimeInterval) {
    timeout?.invalidate()
    timeout = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
      self?.finish()
    }
    manager.startUpdatingLocation()
  }

  private func isFresh(_ fix: CLLocation) -> Bool {
    let age = Date().timeIntervalSince(fix.timestamp)
    return (0...8).contains(age) && fix.horizontalAccuracy.isFinite && fix.horizontalAccuracy > 0
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard readResult != nil, let fix = locations.last(where: isFresh) else { return }
    consider(fix)
  }

  private func consider(_ fix: CLLocation) {
    if fix.horizontalAccuracy < (bestFix?.horizontalAccuracy ?? .infinity) {
      bestFix = fix
    }
    if readingAtShutter || fix.horizontalAccuracy <= 25 { finish() }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    if (error as? CLError)?.code != .locationUnknown { finish() }
  }

  func finish() {
    guard timeout != nil else { return }
    let result = readResult
    readResult = nil
    readingAtShutter = false
    manager.stopUpdatingLocation()
    timeout?.invalidate()
    timeout = nil
    let fix = bestFix
    bestFix = nil
    result?(fix.map {
      ["latitude": $0.coordinate.latitude, "longitude": $0.coordinate.longitude,
       "accuracyMeters": $0.horizontalAccuracy]
    })
  }
}
