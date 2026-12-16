import 'dart:async';

import 'package:flutter/services.dart';

enum AudioRouteType { loudspeaker, bluetooth, wiredHeadset, earpiece, unknown }

enum AudioInterruptionReason {
  audioFocusLost,
  incomingCall,
  routeChanged,
  unknown,
}

class AudioCapabilitiesInfo {
  const AudioCapabilitiesInfo({
    required this.activeRoute,
    required this.isBluetoothConnected,
    required this.isLoudspeakerActive,
    required this.echoCancellationSupported,
    required this.noiseSuppressionSupported,
  });

  final AudioRouteType activeRoute;
  final bool isBluetoothConnected;
  final bool isLoudspeakerActive;
  final bool echoCancellationSupported;
  final bool noiseSuppressionSupported;

  factory AudioCapabilitiesInfo.fromMap(Map<Object?, Object?> map) {
    final routeStr = (map['activeRoute'] as String?) ?? 'unknown';
    final route = AudioRouteType.values.firstWhere(
      (e) => e.name == routeStr,
      orElse: () => AudioRouteType.unknown,
    );
    return AudioCapabilitiesInfo(
      activeRoute: route,
      isBluetoothConnected: (map['isBluetoothConnected'] as bool?) ?? false,
      isLoudspeakerActive: (map['isLoudspeakerActive'] as bool?) ?? false,
      echoCancellationSupported:
          (map['echoCancellationSupported'] as bool?) ?? false,
      noiseSuppressionSupported:
          (map['noiseSuppressionSupported'] as bool?) ?? false,
    );
  }
}

/// Replaceable interface managing platform audio routing, focus, loudspeaker
/// output, Bluetooth awareness, and interruption handling.
abstract class AudioSessionService {
  Stream<AudioInterruptionReason> get interruptions;
  Future<AudioCapabilitiesInfo> configureForRecording();
  Future<AudioCapabilitiesInfo> configureForLoudspeakerPlayback();
  Future<void> releaseAudioSession();
  Future<AudioCapabilitiesInfo> queryCapabilities();
  void dispose();
}

class NativeAudioSessionService implements AudioSessionService {
  static const MethodChannel _methodChannel = MethodChannel(
    'com.coser/audio_session',
  );
  static const EventChannel _eventChannel = EventChannel(
    'com.coser/audio_interruptions',
  );

  final StreamController<AudioInterruptionReason> _interruptionController =
      StreamController<AudioInterruptionReason>.broadcast();
  StreamSubscription<dynamic>? _nativeSub;

  NativeAudioSessionService() {
    try {
      _nativeSub = _eventChannel.receiveBroadcastStream().listen(
        (dynamic event) {
          final reasonStr = event?.toString() ?? 'unknown';
          final reason = AudioInterruptionReason.values.firstWhere(
            (e) => e.name == reasonStr,
            orElse: () => AudioInterruptionReason.unknown,
          );
          if (!_interruptionController.isClosed) {
            _interruptionController.add(reason);
          }
        },
        onError: (_) {
          // Platform channel unavailable (e.g., unit test environment).
        },
      );
    } catch (_) {
      // Safe fallback when running outside Android/iOS host.
    }
  }

  @override
  Stream<AudioInterruptionReason> get interruptions =>
      _interruptionController.stream;

  @override
  Future<AudioCapabilitiesInfo> configureForRecording() async {
    try {
      final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
        'configureForRecording',
      );
      if (result != null) {
        return AudioCapabilitiesInfo.fromMap(result);
      }
    } catch (_) {}
    return _fallbackCapabilities(loudspeaker: false);
  }

  @override
  Future<AudioCapabilitiesInfo> configureForLoudspeakerPlayback() async {
    try {
      final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
        'configureForLoudspeakerPlayback',
      );
      if (result != null) {
        return AudioCapabilitiesInfo.fromMap(result);
      }
    } catch (_) {}
    return _fallbackCapabilities(loudspeaker: true);
  }

  @override
  Future<void> releaseAudioSession() async {
    try {
      await _methodChannel.invokeMethod<void>('releaseAudioSession');
    } catch (_) {}
  }

  @override
  Future<AudioCapabilitiesInfo> queryCapabilities() async {
    try {
      final result = await _methodChannel.invokeMapMethod<Object?, Object?>(
        'queryCapabilities',
      );
      if (result != null) {
        return AudioCapabilitiesInfo.fromMap(result);
      }
    } catch (_) {}
    return _fallbackCapabilities(loudspeaker: true);
  }

  AudioCapabilitiesInfo _fallbackCapabilities({required bool loudspeaker}) {
    return AudioCapabilitiesInfo(
      activeRoute: loudspeaker
          ? AudioRouteType.loudspeaker
          : AudioRouteType.unknown,
      isBluetoothConnected: false,
      isLoudspeakerActive: loudspeaker,
      echoCancellationSupported: false,
      noiseSuppressionSupported: false,
    );
  }

  @override
  void dispose() {
    _nativeSub?.cancel();
    _interruptionController.close();
  }
}
