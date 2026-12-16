import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, FlutterStreamHandler {
  private var interruptionSink: FlutterEventSink?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let methodChannel = FlutterMethodChannel(
      name: "com.coser/audio_session",
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "configureForRecording":
        self.configureForRecording()
        result(self.buildCapabilitiesMap())
      case "configureForLoudspeakerPlayback":
        self.configureForLoudspeakerPlayback()
        result(self.buildCapabilitiesMap())
      case "releaseAudioSession":
        self.releaseAudioSession()
        result(nil)
      case "queryCapabilities":
        result(self.buildCapabilitiesMap())
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let eventChannel = FlutterEventChannel(
      name: "com.coser/audio_interruptions",
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    interruptionSink = events
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleAudioInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance()
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleRouteChange(_:)),
      name: AVAudioSession.routeChangeNotification,
      object: AVAudioSession.sharedInstance()
    )
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    interruptionSink = nil
    NotificationCenter.default.removeObserver(self)
    return nil
  }

  @objc private func handleAudioInterruption(_ notification: Notification) {
    guard let info = notification.userInfo,
          let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
      return
    }
    if type == .began {
      DispatchQueue.main.async { [weak self] in
        self?.interruptionSink?("audioFocusLost")
      }
    }
  }

  @objc private func handleRouteChange(_ notification: Notification) {
    DispatchQueue.main.async { [weak self] in
      self?.interruptionSink?("routeChanged")
    }
  }

  private func configureForRecording() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(
        .playAndRecord,
        mode: .voiceChat,
        options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
      )
      try session.setActive(true, options: .notifyOthersOnDeactivation)
    } catch {}
  }

  private func configureForLoudspeakerPlayback() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(
        .playAndRecord,
        mode: .spokenAudio,
        options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
      )
      try session.overrideOutputAudioPort(.speaker)
      try session.setActive(true, options: .notifyOthersOnDeactivation)
    } catch {}
  }

  private func releaseAudioSession() {
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func buildCapabilitiesMap() -> [String: Any] {
    let session = AVAudioSession.sharedInstance()
    let outputs = session.currentRoute.outputs
    let btConnected = outputs.contains {
      $0.portType == .bluetoothHFP || $0.portType == .bluetoothA2DP || $0.portType == .bluetoothLE
    }
    let wiredConnected = outputs.contains {
      $0.portType == .headphones || $0.portType == .headsetMic
    }
    let speakerActive = outputs.contains { $0.portType == .builtInSpeaker }
    let route: String
    if btConnected {
      route = "bluetooth"
    } else if wiredConnected {
      route = "wiredHeadset"
    } else if speakerActive {
      route = "loudspeaker"
    } else {
      route = "earpiece"
    }
    return [
      "activeRoute": route,
      "isBluetoothConnected": btConnected,
      "isLoudspeakerActive": speakerActive,
      "echoCancellationSupported": true,
      "noiseSuppressionSupported": true,
    ]
  }
}
