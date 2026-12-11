import CoreBluetooth
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let scan = PicsScan()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 画面を表示している間は消灯させない (信号を常時表示するため)。
    application.isIdleTimerDisabled = true
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PicsScan") else { return }
    FlutterEventChannel(name: "pics/scan", binaryMessenger: registrar.messenger()).setStreamHandler(scan)
  }
}

/// Android の MainActivity と同じく、メーカー ID 0x01CE の広告だけを pics/scan で Dart へ渡す。
final class PicsScan: NSObject, FlutterStreamHandler, CBCentralManagerDelegate {
  private var central: CBCentralManager?
  private var sink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    // 初回は作った時点で権限を尋ね、結果は centralManagerDidUpdateState に届く。
    if let central { apply(central.state) } else { central = CBCentralManager(delegate: self, queue: nil) }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    if central?.state == .poweredOn { central?.stopScan() }
    sink = nil
    return nil
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) { apply(central.state) }

  private func apply(_ state: CBManagerState) {
    guard let sink, let central else { return }
    switch state {
    case .poweredOn:
      // サービス UUID を指定しない検索は、アプリが背面にあると結果が届かない。前面で使う。
      central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    case .unauthorized:
      sink(FlutterError(code: "permission", message: "Bluetooth の権限が必要です。設定から許可して再試行してください。", details: nil))
    case .poweredOff:
      sink(FlutterError(code: "bluetooth", message: "Bluetooth をオンにして再試行してください。", details: nil))
    case .unsupported:
      sink(FlutterError(code: "bluetooth", message: "この端末では Bluetooth の検索を使えません。", details: nil))
    default:
      break  // unknown と resetting は、次の状態の通知を待つ。
    }
  }

  func centralManager(
    _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any], rssi RSSI: NSNumber
  ) {
    // iOS はメーカー ID (リトルエンディアンの 2 バイト) を先頭に付けたまま渡す。
    // Android の getManufacturerSpecificData に合わせて外し、残りを data にする。
    guard let sink, let raw = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data else { return }
    let bytes = [UInt8](raw)
    // RSSI の 127 は「測れなかった」の意味なので捨てる。
    guard bytes.count >= 2, bytes[0] == 0xCE, bytes[1] == 0x01, RSSI.intValue != 127 else { return }
    // iOS は機器のアドレスを出さないので、この端末の中で機器ごとに決まる識別子を source にする。
    sink([
      "data": FlutterStandardTypedData(bytes: Data(bytes[2...])),
      "rssi": RSSI.intValue,
      "source": peripheral.identifier.uuidString,
    ])
  }
}
