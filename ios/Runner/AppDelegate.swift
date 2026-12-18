import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, FlutterStreamHandler, AVAudioPlayerDelegate {
  private var interruptionSink: FlutterEventSink?

  private var wavPlaybackGeneration: Int = 0
  private var activeAudioPlayer: AVAudioPlayer?
  private var pendingWavResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationWillTerminate(_ application: UIApplication) {
    stopWavPlayback()
    releaseAudioSession()
    super.applicationWillTerminate(application)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let audioSessionChannel = FlutterMethodChannel(
      name: "com.coser/audio_session",
      binaryMessenger: messenger
    )
    audioSessionChannel.setMethodCallHandler { [weak self] call, result in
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

    let ttsSupportChannel = FlutterMethodChannel(
      name: "com.coser/tts_support",
      binaryMessenger: messenger
    )
    ttsSupportChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "diagnoseLocale":
        let localeTag = (args?["locale"] as? String) ?? ""
        result(self.diagnoseTtsLocale(localeTag))
      case "openInstallTtsData", "openTtsSettings":
        self.openAppSettings(result: result)
      case "playWavBytes":
        guard let typedData = args?["bytes"] as? FlutterStandardTypedData,
              !typedData.data.isEmpty else {
          result(
            FlutterError(
              code: "INVALID_AUDIO",
              message: "Audio payload is empty.",
              details: nil
            )
          )
          return
        }
        self.playWavBytes(typedData.data, result: result)
      case "stopWavPlayback":
        self.stopWavPlayback()
        result(nil)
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
      if let wasSuspended = info[AVAudioSessionInterruptionWasSuspendedKey] as? Bool,
         wasSuspended {
        return
      }
      DispatchQueue.main.async { [weak self] in
        self?.interruptionSink?("audioFocusLost")
      }
    }
  }

  @objc private func handleRouteChange(_ notification: Notification) {
    guard let info = notification.userInfo,
          let reasonValue = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
      return
    }
    // Only report external device removal (e.g. headphones/Bluetooth unplugged).
    // Ignore our own categoryChange / override transitions so recording and TTS
    // playback do not cancel themselves.
    if reason == .oldDeviceUnavailable {
      DispatchQueue.main.async { [weak self] in
        self?.interruptionSink?("routeChanged")
      }
    }
  }

  private func configureForRecording() {
    stopWavPlayback()
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(
        .playAndRecord,
        mode: .voiceChat,
        options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
      )
      try session.overrideOutputAudioPort(.none)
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
      let outputs = session.currentRoute.outputs
      let hasExternalOutput = outputs.contains {
        $0.portType == .bluetoothHFP ||
          $0.portType == .bluetoothA2DP ||
          $0.portType == .bluetoothLE ||
          $0.portType == .headphones ||
          $0.portType == .headsetMic
      }
      try session.overrideOutputAudioPort(hasExternalOutput ? .none : .speaker)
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

  // MARK: - Native TTS Diagnostics & Settings (com.coser/tts_support)

  private func diagnoseTtsLocale(_ localeTag: String) -> [String: Any] {
    let normalized = localeTag
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: "_", with: "-")
    let baseLang = normalized.split(separator: "-").first.map { String($0).lowercased() } ?? ""

    let voices = AVSpeechSynthesisVoice.speechVoices()
    let matchingVoices = voices.filter { voice in
      let vNorm = voice.language.replacingOccurrences(of: "_", with: "-")
      let vBase = vNorm.split(separator: "-").first.map { String($0).lowercased() } ?? ""
      return !baseLang.isEmpty && vBase == baseLang
    }

    let exactMatch = matchingVoices.first {
      $0.language.replacingOccurrences(of: "_", with: "-").caseInsensitiveCompare(normalized) == .orderedSame
    }
    let bestVoice = exactMatch ?? matchingVoices.first

    if let voice = bestVoice {
      return [
        "status": "available",
        "resolvedLocale": voice.language.replacingOccurrences(of: "_", with: "-"),
        "recommendedEngine": "apple.avspeech",
        "defaultEngine": "apple.avspeech",
        "installedEngines": ["apple.avspeech"],
        "hasOfflineVoice": true,
        "canInstallData": true,
      ]
    }

    return [
      "status": "missingData",
      "resolvedLocale": NSNull(),
      "recommendedEngine": "apple.avspeech",
      "defaultEngine": "apple.avspeech",
      "installedEngines": ["apple.avspeech"],
      "hasOfflineVoice": false,
      "canInstallData": true,
    ]
  }

  private func openAppSettings(result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      guard let url = URL(string: UIApplication.openSettingsURLString),
            UIApplication.shared.canOpenURL(url) else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { success in
        result(success)
      }
    }
  }

  // MARK: - In-Memory WAV / Raw PCM Playback (Gemini Generative TTS)

  private func ensureWavContainer(_ rawData: Data) -> Data {
    if rawData.count >= 44,
       String(data: rawData.subdata(in: 0..<4), encoding: .ascii) == "RIFF",
       String(data: rawData.subdata(in: 8..<12), encoding: .ascii) == "WAVE" {
      return rawData
    }
    // Wrap raw 16-bit mono 24 kHz PCM (Gemini 3.8 TTS default) in a 44-byte RIFF/WAVE header.
    let sampleRate: UInt32 = 24000
    let channels: UInt16 = 1
    let bitsPerSample: UInt16 = 16
    let byteRate: UInt32 = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
    let blockAlign: UInt16 = channels * (bitsPerSample / 8)
    let dataSize: UInt32 = UInt32(rawData.count)
    let riffChunkSize: UInt32 = 36 + dataSize

    var header = Data(capacity: 44 + rawData.count)
    header.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
    var leRiff = riffChunkSize.littleEndian
    header.append(Data(bytes: &leRiff, count: 4))
    header.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
    header.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
    var fmtSize: UInt32 = UInt32(16).littleEndian
    header.append(Data(bytes: &fmtSize, count: 4))
    var pcmFormat: UInt16 = UInt16(1).littleEndian
    header.append(Data(bytes: &pcmFormat, count: 2))
    var leChannels = channels.littleEndian
    header.append(Data(bytes: &leChannels, count: 2))
    var leSampleRate = sampleRate.littleEndian
    header.append(Data(bytes: &leSampleRate, count: 4))
    var leByteRate = byteRate.littleEndian
    header.append(Data(bytes: &leByteRate, count: 4))
    var leBlockAlign = blockAlign.littleEndian
    header.append(Data(bytes: &leBlockAlign, count: 2))
    var leBits = bitsPerSample.littleEndian
    header.append(Data(bytes: &leBits, count: 2))
    header.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
    var leDataSize = dataSize.littleEndian
    header.append(Data(bytes: &leDataSize, count: 4))
    header.append(rawData)
    return header
  }

  private func playWavBytes(_ bytes: Data, result: @escaping FlutterResult) {
    stopWavPlayback()
    wavPlaybackGeneration += 1
    let generation = wavPlaybackGeneration
    let wavData = ensureWavContainer(bytes)

    do {
      let player = try AVAudioPlayer(data: wavData)
      player.delegate = self
      player.volume = 1.0
      player.prepareToPlay()
      activeAudioPlayer = player
      pendingWavResult = result
      if !player.play() {
        finishWavResult(generation: generation, error: "Failed to start AVAudioPlayer playback.")
      }
    } catch {
      result(
        FlutterError(
          code: "AUDIO_PLAYER_ERROR",
          message: error.localizedDescription,
          details: nil
        )
      )
    }
  }

  private func finishWavResult(generation: Int, error: String?) {
    guard wavPlaybackGeneration == generation else { return }
    let callback = pendingWavResult
    pendingWavResult = nil
    activeAudioPlayer?.delegate = nil
    activeAudioPlayer = nil
    if let callback = callback {
      if let error = error {
        callback(FlutterError(code: "PLAYBACK_FAILED", message: error, details: nil))
      } else {
        callback(true)
      }
    }
  }

  private func stopWavPlayback() {
    wavPlaybackGeneration += 1
    let player = activeAudioPlayer
    activeAudioPlayer = nil
    player?.delegate = nil
    player?.stop()

    let callback = pendingWavResult
    pendingWavResult = nil
    callback?(false)
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === activeAudioPlayer else { return }
    finishWavResult(
      generation: wavPlaybackGeneration,
      error: flag ? nil : "AVAudioPlayer finished unsuccessfully."
    )
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    guard player === activeAudioPlayer else { return }
    finishWavResult(
      generation: wavPlaybackGeneration,
      error: error?.localizedDescription ?? "Audio decode error."
    )
  }
}
