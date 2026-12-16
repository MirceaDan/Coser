import 'dart:async';

import 'package:coser/models/conversation_turn.dart';
import 'package:coser/services/audio_session_service.dart';
import 'package:coser/services/speech_recognition_service.dart';
import 'package:coser/services/text_to_speech_service.dart';
import 'package:coser/services/translation_service.dart';

class MockSpeechRecognitionService implements SpeechRecognitionService {
  MockSpeechRecognitionService({
    this.availableLocales = const <String>{
      'ro-RO',
      'en-US',
      'en-GB',
      'de-DE',
      'de-AT',
      'de-CH',
      'es-ES',
      'es-MX',
      'fr-FR',
      'ca-ES',
      'pt-PT',
    },
  });

  final Set<String> availableLocales;
  String nextTranscript = 'Unde vă doare?';
  double? nextConfidence = 0.94;
  SpeechRecognitionException? nextError;
  Duration delay = Duration.zero;
  Completer<RecognitionResult>? manualCompleter;

  int recognizeCalls = 0;
  int cancelCalls = 0;
  int stopCalls = 0;
  String? lastRequestedLocale;
  bool _listening = false;

  @override
  bool get isListening => _listening;

  @override
  Future<Set<String>> getAvailableLocales() async => availableLocales;

  @override
  Future<RecognitionResult> recognizeSpeech({
    required String bcp47Locale,
    required Duration listenTimeout,
    void Function(String partialTranscript)? onPartialResult,
  }) async {
    recognizeCalls++;
    lastRequestedLocale = bcp47Locale;
    _listening = true;

    if (nextError != null) {
      _listening = false;
      throw nextError!;
    }

    if (manualCompleter != null) {
      final res = await manualCompleter!.future;
      _listening = false;
      return res;
    }

    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }

    onPartialResult?.call(nextTranscript);
    _listening = false;
    return RecognitionResult(
      transcript: nextTranscript,
      bcp47: bcp47Locale,
      confidence: nextConfidence,
      lowConfidenceWarning: nextConfidence != null && nextConfidence! < 0.65,
    );
  }

  @override
  Future<void> stopListening() async {
    stopCalls++;
    _listening = false;
    if (manualCompleter != null && !manualCompleter!.isCompleted) {
      manualCompleter!.complete(
        RecognitionResult(
          transcript: nextTranscript,
          bcp47: lastRequestedLocale ?? 'ro-RO',
          confidence: nextConfidence,
        ),
      );
    }
  }

  @override
  Future<void> cancelListening() async {
    cancelCalls++;
    _listening = false;
    if (manualCompleter != null && !manualCompleter!.isCompleted) {
      manualCompleter!.completeError(
        const SpeechRecognitionException(SpeechFailureCode.cancelled, 'Anulat'),
      );
    }
  }
}

class MockTranslationService implements TranslationService {
  MockTranslationService({
    this.supportedCodes = const <String>{
      'ro',
      'en',
      'de',
      'es',
      'fr',
      'it',
      'ca',
      'pt',
      'uk',
      'hu',
      'ar',
    },
  });

  final Set<String> supportedCodes;
  TranslationException? nextError;
  Duration delay = Duration.zero;
  Completer<TranslationResult>? manualCompleter;
  int translateCalls = 0;

  static const Map<String, String> _dictionary = <String, String>{
    'ro->en:Unde vă doare?': 'Where does it hurt?',
    'en->ro:I have chest pain.': 'Am dureri în piept.',
    'ro->de:Unde vă doare?': 'Wo haben Sie Schmerzen?',
    'de->ro:Ich habe Kopfschmerzen.': 'Am dureri de cap.',
    'ro->es:Unde vă doare?': '¿Dónde le duele?',
    'es->ro:No puedo respirar bien.': 'Nu pot respira bine.',
    'ro->pt:Unde vă doare?': 'Onde dói?',
  };

  @override
  String get providerName => 'Mock On-Device Translator';

  @override
  bool get isOnDevice => true;

  @override
  bool supportsLanguagePair(String sourceCode, String targetCode) {
    final src = normalizeTranslationLanguageCode(sourceCode);
    final dst = normalizeTranslationLanguageCode(targetCode);
    return supportedCodes.contains(src) && supportedCodes.contains(dst);
  }

  @override
  Future<void> ensureModelsReady({
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 90),
    void Function(String languageCode)? onDownloadingModel,
  }) async {}

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 25),
    void Function(String languageCode)? onDownloadingModel,
  }) async {
    translateCalls++;
    if (!supportsLanguagePair(sourceLanguageCode, targetLanguageCode)) {
      throw TranslationException(
        TranslationFailureCode.unsupportedLanguage,
        'Limba $targetLanguageCode nu este suportată.',
      );
    }
    if (nextError != null) {
      throw nextError!;
    }
    if (manualCompleter != null) {
      return manualCompleter!.future;
    }
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }

    final key = '$sourceLanguageCode->$targetLanguageCode:$text';
    final translated = _dictionary[key] ?? '[$targetLanguageCode] $text';
    return TranslationResult(
      sourceText: text,
      translatedText: translated,
      sourceLanguageCode: sourceLanguageCode,
      targetLanguageCode: targetLanguageCode,
      providerName: providerName,
      isOnDevice: true,
    );
  }

  @override
  Future<void> dispose() async {}
}

class MockTextToSpeechService implements TextToSpeechService {
  MockTextToSpeechService({
    this.availableLocales = const <String>{
      'ro-RO',
      'en-US',
      'en-GB',
      'de-DE',
      'de-AT',
      'de-CH',
      'es-ES',
      'es-MX',
      'fr-FR',
    },
  });

  final Set<String> availableLocales;
  TextToSpeechException? nextError;
  Completer<void>? manualSpeakCompleter;
  Completer<void>? _activeSpeakCompleter;
  final List<({String text, String locale})> spokenLog =
      <({String text, String locale})>[];
  int stopCalls = 0;
  int openInstallCalls = 0;
  int openSettingsCalls = 0;
  String? lastInstallEngine;
  bool _speaking = false;

  @override
  bool get isSpeaking => _speaking;

  @override
  Future<Set<String>> getAvailableLocales() async => availableLocales;

  @override
  Future<TtsVoiceAvailability> checkLocaleAvailability(
    String bcp47Locale,
  ) async {
    final norm = bcp47Locale.replaceAll('_', '-');
    final base = norm.split('-').first.toLowerCase();
    for (final loc in availableLocales) {
      final low = loc.toLowerCase();
      if (low == norm.toLowerCase() ||
          low == base ||
          low.startsWith('$base-')) {
        return TtsVoiceAvailability(
          status: TtsAvailabilityStatus.available,
          requestedLocale: norm,
          resolvedLocale: loc,
          hasOfflineVoice: true,
        );
      }
    }
    return TtsVoiceAvailability(
      status: TtsAvailabilityStatus.missingVoiceData,
      requestedLocale: norm,
      canInstallVoiceData: true,
    );
  }

  @override
  Future<void> speak({
    required String text,
    required String bcp47Locale,
  }) async {
    if (nextError != null) {
      throw nextError!;
    }
    _speaking = true;
    spokenLog.add((text: text, locale: bcp47Locale));
    final completer = manualSpeakCompleter;
    if (completer != null) {
      manualSpeakCompleter = null;
      _activeSpeakCompleter = completer;
      await completer.future;
      if (identical(_activeSpeakCompleter, completer)) {
        _activeSpeakCompleter = null;
      }
    }
    _speaking = false;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _speaking = false;
    final active = _activeSpeakCompleter;
    _activeSpeakCompleter = null;
    if (active != null && !active.isCompleted) {
      active.complete();
    }
  }

  @override
  Future<bool> openInstallVoiceData({String? enginePackage}) async {
    openInstallCalls++;
    lastInstallEngine = enginePackage;
    return true;
  }

  @override
  Future<bool> openTtsSettings() async {
    openSettingsCalls++;
    return true;
  }

  @override
  Future<void> dispose() async {}
}

class MockAudioSessionService implements AudioSessionService {
  final StreamController<AudioInterruptionReason> _controller =
      StreamController<AudioInterruptionReason>.broadcast();

  int configureRecordingCalls = 0;
  int configureLoudspeakerCalls = 0;
  int releaseCalls = 0;

  void emitInterruption(AudioInterruptionReason reason) {
    _controller.add(reason);
  }

  @override
  Stream<AudioInterruptionReason> get interruptions => _controller.stream;

  @override
  Future<AudioCapabilitiesInfo> configureForRecording() async {
    configureRecordingCalls++;
    return const AudioCapabilitiesInfo(
      activeRoute: AudioRouteType.loudspeaker,
      isBluetoothConnected: false,
      isLoudspeakerActive: false,
      echoCancellationSupported: true,
      noiseSuppressionSupported: true,
    );
  }

  @override
  Future<AudioCapabilitiesInfo> configureForLoudspeakerPlayback() async {
    configureLoudspeakerCalls++;
    return const AudioCapabilitiesInfo(
      activeRoute: AudioRouteType.loudspeaker,
      isBluetoothConnected: false,
      isLoudspeakerActive: true,
      echoCancellationSupported: true,
      noiseSuppressionSupported: true,
    );
  }

  @override
  Future<void> releaseAudioSession() async {
    releaseCalls++;
  }

  @override
  Future<AudioCapabilitiesInfo> queryCapabilities() async {
    return const AudioCapabilitiesInfo(
      activeRoute: AudioRouteType.loudspeaker,
      isBluetoothConnected: false,
      isLoudspeakerActive: true,
      echoCancellationSupported: true,
      noiseSuppressionSupported: true,
    );
  }

  @override
  void dispose() {
    _controller.close();
  }
}
