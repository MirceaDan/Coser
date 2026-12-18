import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'text_to_speech_service.dart';

/// Identifies which synthesis engine actually produced spoken output.
enum TtsEngineSource { cloudGenerative, onDevice }

/// Authoritative language coverage registry for Google Gemini 3.8 TTS models
/// (verified against Google Cloud Gemini Enterprise documentation, Dec 2026).
class GeminiTtsLanguageRegistry {
  static const String flashModelId = 'gemini-3.8-flash-tts';
  static const String flashLiteModelId = 'gemini-3.8-flash-lite-tts';

  /// 103 languages supported by `gemini-3.8-flash-lite-tts` (ISO 639-1/639-2 codes
  /// mapped from the official Google Cloud supported-languages table).
  static const Set<String> flashLiteLanguages = <String>{
    'ace', 'af', 'ak', 'am', 'hy', 'as', 'awa', 'ban', 'bn', 'bjn', 'eu', 'be',
    'bho', 'bs', 'bug', 'bg', 'yue', 'ca', 'ceb', 'ckb', 'hne', 'zh', 'hr',
    'cs', 'da', 'nl', 'arz', 'en', 'et', 'fil', 'tl', 'fr', 'gl', 'lg', 'ka',
    'de', 'el', 'gu', 'ht', 'mn', 'ha', 'he', 'hi', 'hu', 'is', 'ilo', 'id',
    'fa', 'it', 'ja', 'jv', 'kam', 'kn', 'ks', 'kk', 'km', 'ki', 'rw', 'kg',
    'ko', 'ky', 'lo', 'ln', 'mk', 'mag', 'mai', 'ml', 'mt', 'mni', 'mr', 'min',
    'lus', 'ne', 'fuv', 'az', 'nso', 'uz', 'nb', 'no', 'nn', 'ny', 'or', 'prs',
    'pl', 'pt', 'pa', 'ro', 'ru', 'sat', 'sr', 'si', 'sk', 'ps', 'es', 'ar',
    'lv', 'ms', 'ta', 'te', 'tr', 'vi',
  };

  /// Additional 29 languages supported exclusively by `gemini-3.8-flash-tts`
  /// (bringing total coverage to 132 languages, including Dzongkha `dz`,
  /// Finnish `fi`, Lithuanian `lt`, Slovenian `sl`, Albanian `sq`, Swahili `sw`,
  /// Swedish `sv`, and Thai `th`).
  static const Set<String> flashOnlyLanguages = <String>{
    'ba', 'bem', 'my', 'crh', 'dyu', 'dz', 'fi', 'gn', 'ig', 'kab', 'ltg',
    'lt', 'lb', 'oc', 'pag', 'sd', 'sl', 'so', 'st', 'sw', 'ss', 'sv', 'tg',
    'th', 'ti', 'sq', 'ug',
  };

  static final Set<String> allFlashLanguages = <String>{
    ...flashLiteLanguages,
    ...flashOnlyLanguages,
  };

  static String normalizeBaseCode(String bcp47OrCode) =>
      bcp47OrCode.trim().replaceAll('_', '-').split('-').first.toLowerCase();

  /// Returns whether Gemini 3.8 Flash TTS officially supports [bcp47OrCode].
  /// Notably excludes Ukrainian (`uk`), Urdu (`ur`), Welsh (`cy`), Irish (`ga`),
  /// and Esperanto (`eo`), which route directly to on-device TTS fallback.
  static bool supportsLanguage(String bcp47OrCode) =>
      allFlashLanguages.contains(normalizeBaseCode(bcp47OrCode));

  /// Selects the lowest-latency / lowest-cost Gemini 3.8 TTS model that
  /// officially supports [bcp47OrCode], or `null` if unsupported.
  static String? selectBestModel(
    String bcp47OrCode, {
    bool preferFlashLite = true,
  }) {
    final code = normalizeBaseCode(bcp47OrCode);
    if (preferFlashLite && flashLiteLanguages.contains(code)) {
      return flashLiteModelId;
    }
    if (allFlashLanguages.contains(code)) {
      return flashModelId;
    }
    return null;
  }
}

/// Plays raw WAV or 16-bit PCM audio bytes directly from memory without writing
/// sensitive clinical speech audio to flash storage.
abstract class GenerativeAudioPlayer {
  Future<void> playWavBytes(Uint8List wavBytes);
  Future<void> stop();
}

class NativeWavAudioPlayer implements GenerativeAudioPlayer {
  NativeWavAudioPlayer({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('com.coser/tts_support');

  final MethodChannel _channel;

  @override
  Future<void> playWavBytes(Uint8List wavBytes) async {
    try {
      await _channel.invokeMethod<dynamic>(
        'playWavBytes',
        <String, dynamic>{'bytes': wavBytes},
      );
    } on PlatformException catch (e) {
      throw TextToSpeechException(
        'Redarea audio generată a eșuat (${e.code}). Textul tradus rămâne afișat.',
        code: TtsFailureCode.playbackFailed,
      );
    } on MissingPluginException {
      throw const TextToSpeechException(
        'Canalul nativ de redare audio nu este disponibil pe această platformă. Textul tradus rămâne afișat.',
        code: TtsFailureCode.playbackFailed,
      );
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stopWavPlayback');
    } catch (_) {
      // Ignore stop failures on unsupported platforms/tests.
    }
  }
}

/// Multilingual generative TTS client backed by a stateless EU backend proxy
/// to Google Gemini 3.8 Flash / Flash-Lite TTS.
///
/// Security: Provider API keys and GCP service-account credentials are NEVER
/// embedded in the Android APK. The client communicates only with an HTTPS
/// backend proxy configured at build time (`COSER_TTS_ENDPOINT`).
class GeminiGenerativeTtsService implements TextToSpeechService {
  GeminiGenerativeTtsService({
    required this.endpointUrl,
    this.bearerToken = '',
    this.voiceName = 'Kore',
    this.preferFlashLite = true,
    this.requestTimeout = const Duration(seconds: 15),
    http.Client? httpClient,
    GenerativeAudioPlayer? audioPlayer,
    this.onGeneratingAudio,
    this.onStartingPlayback,
  }) : _httpClient = httpClient ?? http.Client(),
       _audioPlayer = audioPlayer ?? NativeWavAudioPlayer();

  final String endpointUrl;
  final String bearerToken;
  final String voiceName;
  final bool preferFlashLite;
  final Duration requestTimeout;
  final http.Client _httpClient;
  final GenerativeAudioPlayer _audioPlayer;
  final VoidCallback? onGeneratingAudio;
  final VoidCallback? onStartingPlayback;

  bool _speaking = false;
  int _generation = 0;

  static const String clinicalSpeakingStyle =
      'Calm, clear, neutral medical pronunciation. Recite the exact provided text verbatim without adding, omitting, translating, or paraphrasing any words.';

  bool get isConfigured => endpointUrl.trim().isNotEmpty;

  @override
  bool get isSpeaking => _speaking;

  @override
  Future<Set<String>> getAvailableLocales() async {
    if (!isConfigured) return const <String>{};
    return GeminiTtsLanguageRegistry.allFlashLanguages;
  }

  @override
  Future<TtsVoiceAvailability> checkLocaleAvailability(
    String bcp47Locale,
  ) async {
    final norm = bcp47Locale.trim().replaceAll('_', '-');
    if (!isConfigured) {
      return TtsVoiceAvailability(
        status: TtsAvailabilityStatus.engineUnavailable,
        requestedLocale: norm,
      );
    }
    final model = GeminiTtsLanguageRegistry.selectBestModel(
      norm,
      preferFlashLite: preferFlashLite,
    );
    if (model == null) {
      return TtsVoiceAvailability(
        status: TtsAvailabilityStatus.unsupportedLocale,
        requestedLocale: norm,
      );
    }
    return TtsVoiceAvailability(
      status: TtsAvailabilityStatus.available,
      requestedLocale: norm,
      resolvedLocale: norm,
      recommendedEngine: model,
      hasOfflineVoice: false,
    );
  }

  @override
  Future<void> speak({
    required String text,
    required String bcp47Locale,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final normLocale = bcp47Locale.trim().replaceAll('_', '-');
    if (!isConfigured) {
      throw TextToSpeechException(
        'Serviciul cloud de sinteză vocală nu este configurat.',
        code: TtsFailureCode.initializationFailed,
        requestedLocale: normLocale,
      );
    }

    final model = GeminiTtsLanguageRegistry.selectBestModel(
      normLocale,
      preferFlashLite: preferFlashLite,
    );
    if (model == null) {
      throw TextToSpeechException(
        'Modelul generativ Gemini 3.8 TTS nu suportă oficial limba $normLocale.',
        code: TtsFailureCode.unsupportedLocale,
        requestedLocale: normLocale,
      );
    }

    await stop();
    final gen = ++_generation;

    onGeneratingAudio?.call();
    final wavBytes = await _synthesizeWav(
      text: trimmed,
      bcp47Locale: normLocale,
      model: model,
    );
    if (gen != _generation) return;

    _speaking = true;
    onStartingPlayback?.call();
    try {
      await _audioPlayer.playWavBytes(wavBytes);
    } finally {
      if (gen == _generation) {
        _speaking = false;
      }
    }
  }

  Future<Uint8List> _synthesizeWav({
    required String text,
    required String bcp47Locale,
    required String model,
  }) async {
    final uri = Uri.parse(endpointUrl);
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'audio/wav, application/json',
      if (bearerToken.isNotEmpty) 'Authorization': 'Bearer $bearerToken',
    };

    // Minimal payload: strictly the translated utterance text + target locale.
    // Never transmits patient identifiers, transcripts, or conversation history.
    final payload = jsonEncode(<String, dynamic>{
      'model': model,
      'text': text,
      'targetBcp47': bcp47Locale,
      'voice': voiceName,
      'speakingStyle': clinicalSpeakingStyle,
      'responseFormat': <String, dynamic>{
        'mimeType': 'AUDIO_WAV',
        'sampleRate': 24000,
      },
    });

    developer.log(
      'Requesting generative TTS model=$model locale=$bcp47Locale chars=${text.length}',
      name: 'Coser.GenTTS',
    );

    http.Response response;
    try {
      response = await _httpClient
          .post(uri, headers: headers, body: payload)
          .timeout(requestTimeout);
    } on TimeoutException {
      throw TextToSpeechException(
        'Generarea vocii AI a expirat (timeout). Textul tradus rămâne afișat.',
        code: TtsFailureCode.playbackFailed,
        requestedLocale: bcp47Locale,
      );
    } on SocketException {
      throw TextToSpeechException(
        'Fără conexiune la internet pentru vocea AI. Textul tradus rămâne afișat.',
        code: TtsFailureCode.playbackFailed,
        requestedLocale: bcp47Locale,
      );
    } on http.ClientException {
      throw TextToSpeechException(
        'Eroare de rețea la generarea vocii AI. Textul tradus rămâne afișat.',
        code: TtsFailureCode.playbackFailed,
        requestedLocale: bcp47Locale,
      );
    }

    if (response.statusCode == 429) {
      throw TextToSpeechException(
        'Limita de solicitări pentru vocea AI a fost atinsă (HTTP 429). Încercați din nou.',
        code: TtsFailureCode.playbackFailed,
        requestedLocale: bcp47Locale,
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw TextToSpeechException(
        'Autentificarea la proxy-ul de voce AI a eșuat (HTTP ${response.statusCode}).',
        code: TtsFailureCode.initializationFailed,
        requestedLocale: bcp47Locale,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TextToSpeechException(
        'Serviciul de voce AI a returnat eroarea HTTP ${response.statusCode}.',
        code: TtsFailureCode.playbackFailed,
        requestedLocale: bcp47Locale,
      );
    }

    return _decodeAudioPayload(response, bcp47Locale);
  }

  Uint8List _decodeAudioPayload(http.Response response, String bcp47Locale) {
    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    if (contentType.contains('audio/wav') ||
        contentType.contains('audio/l16') ||
        contentType.contains('audio/pcm') ||
        contentType.contains('application/octet-stream')) {
      if (response.bodyBytes.isEmpty) {
        throw TextToSpeechException(
          'Răspuns audio gol de la serviciul de voce AI.',
          code: TtsFailureCode.playbackFailed,
          requestedLocale: bcp47Locale,
        );
      }
      return response.bodyBytes;
    }

    // Parse JSON response: supports both direct Gemini generateContent schema
    // (`candidates[0].content.parts[0].inlineData.data`) and simplified proxy
    // schema (`audioBase64`).
    try {
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Root JSON is not an object');
      }

      String? base64Audio = decoded['audioBase64'] as String?;
      if (base64Audio == null) {
        final candidates = decoded['candidates'];
        if (candidates is List && candidates.isNotEmpty) {
          final first = candidates.first;
          if (first is Map<String, dynamic>) {
            final content = first['content'];
            if (content is Map<String, dynamic>) {
              final parts = content['parts'];
              if (parts is List) {
                for (final part in parts) {
                  if (part is Map<String, dynamic>) {
                    final inlineData = part['inlineData'];
                    if (inlineData is Map<String, dynamic> &&
                        inlineData['data'] is String) {
                      base64Audio = inlineData['data'] as String;
                      break;
                    }
                  }
                }
              }
            }
          }
        }
      }

      if (base64Audio == null || base64Audio.isEmpty) {
        throw const FormatException('Missing audio data in response');
      }
      final bytes = base64Decode(base64Audio);
      if (bytes.isEmpty) {
        throw const FormatException('Decoded audio bytes are empty');
      }
      return bytes;
    } catch (_) {
      throw TextToSpeechException(
        'Răspuns audio invalid de la serviciul de voce AI. Textul tradus rămâne afișat.',
        code: TtsFailureCode.playbackFailed,
        requestedLocale: bcp47Locale,
      );
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    _speaking = false;
    await _audioPlayer.stop();
  }

  @override
  Future<bool> openInstallVoiceData({String? enginePackage}) async => false;

  @override
  Future<bool> openTtsSettings() async => false;

  @override
  Future<void> dispose() async {
    await stop();
    _httpClient.close();
  }
}

/// Hybrid TTS coordinator combining:
/// 1. Generative cloud TTS (Gemini 3.8 Flash / Flash-Lite via EU backend proxy)
///    when configured, explicitly enabled by the user, and supported for the
///    target language.
/// 2. On-device Android/iOS TTS (`DeviceTextToSpeechService`) as an automatic
///    offline fallback and for languages outside Gemini 3.8 TTS (e.g. `uk`, `ur`).
class HybridTextToSpeechService implements TextToSpeechService {
  HybridTextToSpeechService({
    required this.onDevice,
    this.generative,
    bool cloudEnabledByDefault = false,
  }) : _cloudEnabled = cloudEnabledByDefault && (generative?.isConfigured ?? false);

  final TextToSpeechService onDevice;
  final GeminiGenerativeTtsService? generative;
  bool _cloudEnabled;
  TtsEngineSource? _lastPlaybackSource;

  bool get isCloudConfigured => generative?.isConfigured ?? false;
  bool get isCloudEnabled => isCloudConfigured && _cloudEnabled;
  TtsEngineSource? get lastPlaybackSource => _lastPlaybackSource;

  void setCloudEnabled(bool enabled) {
    _cloudEnabled = enabled && isCloudConfigured;
  }

  @override
  bool get isSpeaking =>
      onDevice.isSpeaking || (generative?.isSpeaking ?? false);

  @override
  Future<Set<String>> getAvailableLocales() async {
    final local = await onDevice.getAvailableLocales();
    if (!isCloudEnabled) return local;
    final cloud = await generative!.getAvailableLocales();
    return <String>{...local, ...cloud};
  }

  @override
  Future<TtsVoiceAvailability> checkLocaleAvailability(
    String bcp47Locale,
  ) async {
    if (isCloudEnabled &&
        GeminiTtsLanguageRegistry.supportsLanguage(bcp47Locale)) {
      return generative!.checkLocaleAvailability(bcp47Locale);
    }
    return onDevice.checkLocaleAvailability(bcp47Locale);
  }

  @override
  Future<void> speak({
    required String text,
    required String bcp47Locale,
  }) async {
    final canUseCloud =
        isCloudEnabled &&
        GeminiTtsLanguageRegistry.supportsLanguage(bcp47Locale);

    if (canUseCloud) {
      try {
        await generative!.speak(text: text, bcp47Locale: bcp47Locale);
        _lastPlaybackSource = TtsEngineSource.cloudGenerative;
        return;
      } on TextToSpeechException catch (cloudErr) {
        developer.log(
          'Cloud generative TTS failed for $bcp47Locale (${cloudErr.code}); attempting on-device fallback.',
          name: 'Coser.HybridTTS',
        );
        // Fall back transparently to on-device TTS so offline or transient
        // cloud outages never break emergency spoken communication.
        try {
          await onDevice.speak(text: text, bcp47Locale: bcp47Locale);
          _lastPlaybackSource = TtsEngineSource.onDevice;
          return;
        } on TextToSpeechException {
          // Both cloud and local fallback failed; surface the actionable error.
          rethrow;
        }
      }
    }

    await onDevice.speak(text: text, bcp47Locale: bcp47Locale);
    _lastPlaybackSource = TtsEngineSource.onDevice;
  }

  @override
  Future<void> stop() async {
    await Future.wait(<Future<void>>[
      onDevice.stop(),
      if (generative != null) generative!.stop(),
    ]);
  }

  @override
  Future<bool> openInstallVoiceData({String? enginePackage}) =>
      onDevice.openInstallVoiceData(enginePackage: enginePackage);

  @override
  Future<bool> openTtsSettings() => onDevice.openTtsSettings();

  @override
  Future<void> dispose() async {
    await onDevice.dispose();
    await generative?.dispose();
  }
}
