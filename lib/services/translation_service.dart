import 'dart:async';
import 'dart:convert';

import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:http/http.dart' as http;

import '../models/conversation_turn.dart';

enum TranslationFailureCode {
  unsupportedLanguage,
  modelDownloadFailed,
  networkError,
  timeout,
  providerError,
}

class TranslationException implements Exception {
  const TranslationException(this.code, this.message);

  final TranslationFailureCode code;
  final String message;

  @override
  String toString() => 'TranslationException($code): $message';
}

/// Replaceable interface for machine translation (MT).
abstract class TranslationService {
  String get providerName;
  bool get isOnDevice;
  bool supportsLanguagePair(String sourceCode, String targetCode);

  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 15),
  });

  Future<void> dispose();
}

/// Real on-device neural machine translation using Google ML Kit Translation.
/// Preserves privacy by keeping text on-device after downloading language packs.
class MlKitTranslationService implements TranslationService {
  final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();
  final Map<String, OnDeviceTranslator> _translators =
      <String, OnDeviceTranslator>{};

  static final Map<String, TranslateLanguage> _codeToMlKit =
      <String, TranslateLanguage>{
        for (final lang in TranslateLanguage.values)
          lang.bcpCode.toLowerCase(): lang,
        'nb': TranslateLanguage.norwegian,
      };

  @override
  String get providerName => 'Google ML Kit (On-Device)';

  @override
  bool get isOnDevice => true;

  @override
  bool supportsLanguagePair(String sourceCode, String targetCode) {
    return _codeToMlKit.containsKey(sourceCode.toLowerCase()) &&
        _codeToMlKit.containsKey(targetCode.toLowerCase());
  }

  Future<bool> isModelDownloaded(String languageCode) async {
    final lang = _codeToMlKit[languageCode.toLowerCase()];
    if (lang == null) return false;
    return _modelManager.isModelDownloaded(lang.bcpCode);
  }

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final src = _codeToMlKit[sourceLanguageCode.toLowerCase()];
    final dst = _codeToMlKit[targetLanguageCode.toLowerCase()];
    if (src == null || dst == null) {
      throw TranslationException(
        TranslationFailureCode.unsupportedLanguage,
        'Traducerea offline ML Kit nu suportă perechea $sourceLanguageCode → $targetLanguageCode.',
      );
    }

    if (sourceLanguageCode.toLowerCase() == targetLanguageCode.toLowerCase()) {
      return TranslationResult(
        sourceText: text,
        translatedText: text,
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        providerName: providerName,
        isOnDevice: true,
      );
    }

    try {
      for (final lang in <TranslateLanguage>[src, dst]) {
        final downloaded = await _modelManager.isModelDownloaded(lang.bcpCode);
        if (!downloaded) {
          final ok = await _modelManager
              .downloadModel(lang.bcpCode, isWifiRequired: false)
              .timeout(timeout);
          if (!ok) {
            throw TranslationException(
              TranslationFailureCode.modelDownloadFailed,
              'Nu s-a putut descărca pachetul offline pentru ${lang.bcpCode}. Verificați conexiunea la internet.',
            );
          }
        }
      }

      final key = '${src.bcpCode}->${dst.bcpCode}';
      final translator = _translators.putIfAbsent(
        key,
        () => OnDeviceTranslator(sourceLanguage: src, targetLanguage: dst),
      );

      final translated = await translator.translateText(text).timeout(timeout);
      return TranslationResult(
        sourceText: text,
        translatedText: translated,
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        providerName: providerName,
        isOnDevice: true,
      );
    } on TimeoutException {
      throw const TranslationException(
        TranslationFailureCode.timeout,
        'Traducerea a depășit timpul limită.',
      );
    } on TranslationException {
      rethrow;
    } catch (_) {
      throw const TranslationException(
        TranslationFailureCode.providerError,
        'Eroare la motorul de traducere pe dispozitiv.',
      );
    }
  }

  @override
  Future<void> dispose() async {
    for (final t in _translators.values) {
      await t.close();
    }
    _translators.clear();
  }
}

/// Optional configurable cloud translation backend proxy (e.g., hospital-hosted
/// LibreTranslate or authenticated translation proxy).
/// Endpoint is injected via `--dart-define=COSER_TRANSLATE_ENDPOINT=...` and
/// never stores privileged API keys in source control.
class CloudTranslationService implements TranslationService {
  CloudTranslationService({
    required this.endpointUrl,
    this.bearerToken,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String endpointUrl;
  final String? bearerToken;
  final http.Client _client;

  bool get isConfigured => endpointUrl.trim().isNotEmpty;

  @override
  String get providerName => 'Cloud Translation Proxy';

  @override
  bool get isOnDevice => false;

  @override
  bool supportsLanguagePair(String sourceCode, String targetCode) =>
      isConfigured;

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (!isConfigured) {
      throw const TranslationException(
        TranslationFailureCode.unsupportedLanguage,
        'Nu există un backend cloud de traducere configurat.',
      );
    }

    try {
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (bearerToken != null && bearerToken!.isNotEmpty) {
        headers['Authorization'] = 'Bearer $bearerToken';
      }

      final response = await _client
          .post(
            Uri.parse(endpointUrl),
            headers: headers,
            body: jsonEncode(<String, dynamic>{
              'q': text,
              'source': sourceLanguageCode,
              'target': targetLanguageCode,
              'format': 'text',
            }),
          )
          .timeout(timeout);

      if (response.statusCode != 200) {
        throw TranslationException(
          TranslationFailureCode.providerError,
          'Serviciul de traducere a răspuns cu codul HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final translated =
          (decoded['translatedText'] ?? decoded['translation'] ?? '')
              .toString()
              .trim();
      if (translated.isEmpty) {
        throw const TranslationException(
          TranslationFailureCode.providerError,
          'Serviciul de traducere a returnat un răspuns gol.',
        );
      }

      return TranslationResult(
        sourceText: text,
        translatedText: translated,
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        providerName: providerName,
        isOnDevice: false,
      );
    } on TimeoutException {
      throw const TranslationException(
        TranslationFailureCode.timeout,
        'Conexiunea la serverul de traducere a expirat.',
      );
    } on TranslationException {
      rethrow;
    } catch (_) {
      throw const TranslationException(
        TranslationFailureCode.networkError,
        'Lipsă conexiune la rețea sau serverul de traducere nu poate fi contactat.',
      );
    }
  }

  @override
  Future<void> dispose() async {
    _client.close();
  }
}

/// Prefers on-device ML Kit translation and falls back to configured cloud
/// proxy when a language is unsupported on-device.
class CompositeTranslationService implements TranslationService {
  CompositeTranslationService({required this.onDevice, this.cloud});

  final TranslationService onDevice;
  final CloudTranslationService? cloud;

  bool get hasCloudFallback => cloud != null && cloud!.isConfigured;

  @override
  String get providerName => hasCloudFallback
      ? '${onDevice.providerName} + ${cloud!.providerName}'
      : onDevice.providerName;

  @override
  bool get isOnDevice => !hasCloudFallback;

  @override
  bool supportsLanguagePair(String sourceCode, String targetCode) {
    if (onDevice.supportsLanguagePair(sourceCode, targetCode)) return true;
    if (hasCloudFallback &&
        cloud!.supportsLanguagePair(sourceCode, targetCode)) {
      return true;
    }
    return false;
  }

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (onDevice.supportsLanguagePair(sourceLanguageCode, targetLanguageCode)) {
      return onDevice.translate(
        text: text,
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        timeout: timeout,
      );
    }
    if (hasCloudFallback &&
        cloud!.supportsLanguagePair(sourceLanguageCode, targetLanguageCode)) {
      return cloud!.translate(
        text: text,
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        timeout: timeout,
      );
    }
    throw TranslationException(
      TranslationFailureCode.unsupportedLanguage,
      'Traducerea nu este disponibilă pentru perechea $sourceLanguageCode ↔ $targetLanguageCode. Coser nu substituie automat cu engleza.',
    );
  }

  @override
  Future<void> dispose() async {
    await onDevice.dispose();
    await cloud?.dispose();
  }
}
