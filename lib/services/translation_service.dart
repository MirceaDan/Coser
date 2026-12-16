import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/services.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:http/http.dart' as http;

import '../models/conversation_turn.dart';

enum TranslationFailureCode {
  unsupportedLanguage,
  initializationFailed,
  modelDownloadFailed,
  networkError,
  timeout,
  providerError,
}

class TranslationException implements Exception {
  const TranslationException(
    this.code,
    this.message, {
    this.diagnosticDetail,
  });

  final TranslationFailureCode code;
  final String message;

  /// Non-sensitive technical detail (e.g. PlatformException code) for logs.
  final String? diagnosticDetail;

  @override
  String toString() => diagnosticDetail == null
      ? 'TranslationException($code): $message'
      : 'TranslationException($code): $message [$diagnosticDetail]';
}

/// Normalizes a BCP-47 locale or language identifier (e.g. `en-US`, `de_AT`,
/// `zh-Hans-CN`, `nb-NO`, `iw`, `in`, `fil`) to its base ISO/ML Kit code.
String normalizeTranslationLanguageCode(String rawCode) {
  final cleaned = rawCode.trim().replaceAll('_', '-').toLowerCase();
  if (cleaned.isEmpty) return '';
  final primary = cleaned.split('-').first;
  switch (primary) {
    case 'nb':
    case 'nn':
      return 'no';
    case 'iw':
      return 'he';
    case 'in':
      return 'id';
    case 'fil':
      return 'tl';
    default:
      return primary;
  }
}

/// Replaceable interface for machine translation (MT).
abstract class TranslationService {
  String get providerName;
  bool get isOnDevice;
  bool supportsLanguagePair(String sourceCode, String targetCode);

  /// Ensures any required offline translation models are downloaded and ready.
  /// Providers that do not require local model downloads are no-ops.
  Future<void> ensureModelsReady({
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 90),
    void Function(String languageCode)? onDownloadingModel,
  }) async {}

  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 25),
    void Function(String languageCode)? onDownloadingModel,
  });

  Future<void> dispose();
}

/// Thin platform-channel adapter over `google_mlkit_translation` so
/// `MlKitTranslationService` can be unit-tested without mocking production logic.
abstract class MlKitTranslatorBackend {
  Future<bool> isModelDownloaded(String bcpCode);
  Future<bool> downloadModel(String bcpCode, {bool isWifiRequired = false});
  Future<String> translateText({
    required TranslateLanguage source,
    required TranslateLanguage target,
    required String text,
  });
  Future<void> closeTranslator({
    required TranslateLanguage source,
    required TranslateLanguage target,
  });
  Future<void> dispose();
}

class _DefaultMlKitTranslatorBackend implements MlKitTranslatorBackend {
  final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();
  final Map<String, OnDeviceTranslator> _translators =
      <String, OnDeviceTranslator>{};

  String _pairKey(TranslateLanguage source, TranslateLanguage target) =>
      '${source.bcpCode}->${target.bcpCode}';

  @override
  Future<bool> isModelDownloaded(String bcpCode) =>
      _modelManager.isModelDownloaded(bcpCode);

  @override
  Future<bool> downloadModel(String bcpCode, {bool isWifiRequired = false}) =>
      _modelManager.downloadModel(bcpCode, isWifiRequired: isWifiRequired);

  @override
  Future<String> translateText({
    required TranslateLanguage source,
    required TranslateLanguage target,
    required String text,
  }) async {
    final key = _pairKey(source, target);
    final translator = _translators.putIfAbsent(
      key,
      () => OnDeviceTranslator(sourceLanguage: source, targetLanguage: target),
    );
    return translator.translateText(text);
  }

  @override
  Future<void> closeTranslator({
    required TranslateLanguage source,
    required TranslateLanguage target,
  }) async {
    final removed = _translators.remove(_pairKey(source, target));
    if (removed != null) {
      await removed.close();
    }
  }

  @override
  Future<void> dispose() async {
    final instances = _translators.values.toList(growable: false);
    _translators.clear();
    for (final translator in instances) {
      try {
        await translator.close();
      } catch (_) {}
    }
  }
}

/// Real on-device neural machine translation using Google ML Kit Translation.
/// Preserves privacy by keeping text on-device after downloading language packs.
class MlKitTranslationService implements TranslationService {
  MlKitTranslationService({
    MlKitTranslatorBackend? backend,
    this.modelDownloadTimeout = const Duration(seconds: 90),
  }) : _backend = backend ?? _DefaultMlKitTranslatorBackend();

  final MlKitTranslatorBackend _backend;
  final Duration modelDownloadTimeout;

  /// Deduplicates concurrent model downloads for the same language code.
  final Map<String, Future<void>> _inFlightDownloads = <String, Future<void>>{};
  bool _disposed = false;

  static final Map<String, TranslateLanguage> _codeToMlKit =
      <String, TranslateLanguage>{
        for (final lang in TranslateLanguage.values)
          lang.bcpCode.toLowerCase(): lang,
        'nb': TranslateLanguage.norwegian,
        'nn': TranslateLanguage.norwegian,
      };

  static TranslateLanguage? resolveLanguage(String rawCode) {
    final normalized = normalizeTranslationLanguageCode(rawCode);
    if (normalized.isEmpty) return null;
    return _codeToMlKit[normalized];
  }

  @override
  String get providerName => 'Google ML Kit (On-Device)';

  @override
  bool get isOnDevice => true;

  @override
  bool supportsLanguagePair(String sourceCode, String targetCode) {
    return resolveLanguage(sourceCode) != null &&
        resolveLanguage(targetCode) != null;
  }

  Future<bool> isModelDownloaded(String languageCode) async {
    final lang = resolveLanguage(languageCode);
    if (lang == null) return false;
    if (lang == TranslateLanguage.english) return true;
    return _backend.isModelDownloaded(lang.bcpCode);
  }

  void _logDiagnostic({
    required String stage,
    required String pair,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final detail = _summarizeError(error);
    developer.log(
      '[$providerName] stage=$stage pair=$pair error=$detail',
      name: 'coser.translation',
      error: error,
      stackTrace: stackTrace,
    );
  }

  static String _summarizeError(Object? error) {
    if (error == null) return 'none';
    if (error is PlatformException) {
      final msg = (error.message ?? '').trim();
      return 'PlatformException(code=${error.code}, message=${msg.isEmpty ? "empty" : msg})';
    }
    return '${error.runtimeType}: $error';
  }

  static bool _looksLikeNetworkError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('network') ||
        text.contains('unknownhost') ||
        text.contains('unable to resolve host') ||
        text.contains('connection') ||
        text.contains('offline') ||
        text.contains('internet') ||
        text.contains('failed to download');
  }

  static bool _looksLikeMissingModelError(Object error) {
    if (error is PlatformException) {
      final code = error.code.toLowerCase();
      final msg = (error.message ?? '').toLowerCase();
      if (code.contains('building translator') ||
          msg.contains('not downloaded') ||
          msg.contains('model')) {
        return true;
      }
    }
    return false;
  }

  Future<void> _ensureSingleModelDownloaded(
    TranslateLanguage lang, {
    required String pair,
    required Duration timeout,
    void Function(String languageCode)? onDownloadingModel,
  }) {
    // English is ML Kit Translate's built-in pivot language and does not
    // require a separate remote download.
    if (lang == TranslateLanguage.english) return Future<void>.value();

    final code = lang.bcpCode;
    final existing = _inFlightDownloads[code];
    if (existing != null) {
      onDownloadingModel?.call(code);
      return existing;
    }

    // Register synchronously before any await so concurrent calls share one check+download.
    late final Future<void> operation;
    operation = _checkAndDownloadSingleModel(
      code,
      pair: pair,
      timeout: timeout,
      onDownloadingModel: onDownloadingModel,
    ).whenComplete(() {
      if (identical(_inFlightDownloads[code], operation)) {
        _inFlightDownloads.remove(code);
      }
    });
    _inFlightDownloads[code] = operation;
    return operation;
  }

  Future<void> _checkAndDownloadSingleModel(
    String code, {
    required String pair,
    required Duration timeout,
    void Function(String languageCode)? onDownloadingModel,
  }) async {
    bool downloaded;
    try {
      downloaded = await _backend.isModelDownloaded(code).timeout(timeout);
    } on TimeoutException catch (e, st) {
      _logDiagnostic(
        stage: 'model_check_timeout',
        pair: pair,
        error: e,
        stackTrace: st,
      );
      throw TranslationException(
        TranslationFailureCode.timeout,
        'Verificarea pachetului offline pentru $code a depășit timpul limită.',
        diagnosticDetail: 'model_check_timeout:$code',
      );
    } catch (e, st) {
      _logDiagnostic(
        stage: 'model_check_failed',
        pair: pair,
        error: e,
        stackTrace: st,
      );
      throw TranslationException(
        TranslationFailureCode.initializationFailed,
        'Motorul de traducere offline ML Kit nu s-a putut inițializa pentru limba $code.',
        diagnosticDetail: _summarizeError(e),
      );
    }

    if (downloaded) return;

    onDownloadingModel?.call(code);
    await _runModelDownload(code, pair: pair, timeout: timeout);
  }

  Future<void> _runModelDownload(
    String bcpCode, {
    required String pair,
    required Duration timeout,
  }) async {
    try {
      final ok = await _backend
          .downloadModel(bcpCode, isWifiRequired: false)
          .timeout(timeout);
      if (!ok) {
        _logDiagnostic(
          stage: 'model_download_false',
          pair: pair,
          error: 'downloadModel returned false for $bcpCode',
        );
        throw TranslationException(
          TranslationFailureCode.modelDownloadFailed,
          'Nu s-a putut descărca pachetul offline pentru limba $bcpCode. Verificați conexiunea la internet și încercați din nou.',
          diagnosticDetail: 'download_returned_false:$bcpCode',
        );
      }
    } on TimeoutException catch (e, st) {
      _logDiagnostic(
        stage: 'model_download_timeout',
        pair: pair,
        error: e,
        stackTrace: st,
      );
      throw TranslationException(
        TranslationFailureCode.timeout,
        'Descărcarea pachetului offline pentru limba $bcpCode a depășit timpul limită. Verificați conexiunea la internet.',
        diagnosticDetail: 'model_download_timeout:$bcpCode',
      );
    } on TranslationException {
      rethrow;
    } catch (e, st) {
      _logDiagnostic(
        stage: 'model_download_error',
        pair: pair,
        error: e,
        stackTrace: st,
      );
      final isNet = _looksLikeNetworkError(e);
      throw TranslationException(
        isNet
            ? TranslationFailureCode.networkError
            : TranslationFailureCode.modelDownloadFailed,
        isNet
            ? 'Descărcarea pachetului offline pentru limba $bcpCode necesită conexiune la internet la prima utilizare.'
            : 'Nu s-a putut descărca pachetul offline pentru limba $bcpCode. Verificați conexiunea la internet și spațiul disponibil.',
        diagnosticDetail: _summarizeError(e),
      );
    }
  }

  @override
  Future<void> ensureModelsReady({
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration? timeout,
    void Function(String languageCode)? onDownloadingModel,
  }) async {
    if (_disposed) {
      throw const TranslationException(
        TranslationFailureCode.initializationFailed,
        'Motorul de traducere a fost oprit. Reporniți sesiunea.',
        diagnosticDetail: 'service_disposed',
      );
    }

    final src = resolveLanguage(sourceLanguageCode);
    final dst = resolveLanguage(targetLanguageCode);
    if (src == null || dst == null) {
      throw TranslationException(
        TranslationFailureCode.unsupportedLanguage,
        'Traducerea offline ML Kit nu suportă perechea $sourceLanguageCode → $targetLanguageCode.',
        diagnosticDetail: 'unsupported:$sourceLanguageCode->$targetLanguageCode',
      );
    }
    if (src == dst) return;

    final pair = '${src.bcpCode}->${dst.bcpCode}';
    final effectiveTimeout = timeout ?? modelDownloadTimeout;
    for (final lang in <TranslateLanguage>[src, dst]) {
      await _ensureSingleModelDownloaded(
        lang,
        pair: pair,
        timeout: effectiveTimeout,
        onDownloadingModel: onDownloadingModel,
      );
    }
  }

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 25),
    void Function(String languageCode)? onDownloadingModel,
  }) async {
    if (_disposed) {
      throw const TranslationException(
        TranslationFailureCode.initializationFailed,
        'Motorul de traducere a fost oprit. Reporniți sesiunea.',
        diagnosticDetail: 'service_disposed',
      );
    }

    final src = resolveLanguage(sourceLanguageCode);
    final dst = resolveLanguage(targetLanguageCode);
    if (src == null || dst == null) {
      throw TranslationException(
        TranslationFailureCode.unsupportedLanguage,
        'Traducerea offline ML Kit nu suportă perechea $sourceLanguageCode → $targetLanguageCode.',
        diagnosticDetail: 'unsupported:$sourceLanguageCode->$targetLanguageCode',
      );
    }

    if (src == dst) {
      return TranslationResult(
        sourceText: text,
        translatedText: text,
        sourceLanguageCode: src.bcpCode,
        targetLanguageCode: dst.bcpCode,
        providerName: providerName,
        isOnDevice: true,
      );
    }

    final pair = '${src.bcpCode}->${dst.bcpCode}';
    await ensureModelsReady(
      sourceLanguageCode: src.bcpCode,
      targetLanguageCode: dst.bcpCode,
      timeout: modelDownloadTimeout > timeout ? modelDownloadTimeout : timeout,
      onDownloadingModel: onDownloadingModel,
    );

    try {
      final translated = await _backend
          .translateText(source: src, target: dst, text: text)
          .timeout(timeout);
      return TranslationResult(
        sourceText: text,
        translatedText: translated,
        sourceLanguageCode: src.bcpCode,
        targetLanguageCode: dst.bcpCode,
        providerName: providerName,
        isOnDevice: true,
      );
    } on TimeoutException catch (e, st) {
      _logDiagnostic(
        stage: 'translate_timeout',
        pair: pair,
        error: e,
        stackTrace: st,
      );
      throw const TranslationException(
        TranslationFailureCode.timeout,
        'Traducerea a depășit timpul limită.',
        diagnosticDetail: 'translate_timeout',
      );
    } on TranslationException {
      rethrow;
    } catch (e, st) {
      _logDiagnostic(
        stage: 'translate_error',
        pair: pair,
        error: e,
        stackTrace: st,
      );
      await _backend.closeTranslator(source: src, target: dst);

      if (_looksLikeMissingModelError(e)) {
        throw TranslationException(
          TranslationFailureCode.modelDownloadFailed,
          'Pachetul offline de traducere pentru $pair nu este disponibil. Verificați conexiunea la internet pentru prima descărcare.',
          diagnosticDetail: _summarizeError(e),
        );
      }

      final detail = e is PlatformException
          ? '${e.code}${e.message != null && e.message!.isNotEmpty ? ": ${e.message}" : ""}'
          : e.runtimeType.toString();
      throw TranslationException(
        TranslationFailureCode.providerError,
        'Eroare la motorul de traducere pe dispozitiv ($pair). Încercați din nou.',
        diagnosticDetail: detail,
      );
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _inFlightDownloads.clear();
    await _backend.dispose();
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
    Duration timeout = const Duration(seconds: 12),
    void Function(String languageCode)? onDownloadingModel,
  }) async {
    if (!isConfigured) {
      throw const TranslationException(
        TranslationFailureCode.unsupportedLanguage,
        'Nu există un backend cloud de traducere configurat.',
      );
    }

    final src = normalizeTranslationLanguageCode(sourceLanguageCode);
    final dst = normalizeTranslationLanguageCode(targetLanguageCode);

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
              'source': src,
              'target': dst,
              'format': 'text',
            }),
          )
          .timeout(timeout);

      if (response.statusCode != 200) {
        developer.log(
          '[$providerName] stage=http_error pair=$src->$dst status=${response.statusCode}',
          name: 'coser.translation',
        );
        throw TranslationException(
          TranslationFailureCode.providerError,
          'Serviciul de traducere a răspuns cu codul HTTP ${response.statusCode}.',
          diagnosticDetail: 'http_${response.statusCode}',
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
          diagnosticDetail: 'empty_response',
        );
      }

      return TranslationResult(
        sourceText: text,
        translatedText: translated,
        sourceLanguageCode: src,
        targetLanguageCode: dst,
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
    } catch (e, st) {
      developer.log(
        '[$providerName] stage=network_error pair=$src->$dst error=${e.runtimeType}',
        name: 'coser.translation',
        error: e,
        stackTrace: st,
      );
      throw TranslationException(
        TranslationFailureCode.networkError,
        'Lipsă conexiune la rețea sau serverul de traducere nu poate fi contactat.',
        diagnosticDetail: e.runtimeType.toString(),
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
  Future<void> ensureModelsReady({
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 90),
    void Function(String languageCode)? onDownloadingModel,
  }) async {
    if (onDevice.supportsLanguagePair(sourceLanguageCode, targetLanguageCode)) {
      await onDevice.ensureModelsReady(
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        timeout: timeout,
        onDownloadingModel: onDownloadingModel,
      );
    }
  }

  @override
  Future<TranslationResult> translate({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
    Duration timeout = const Duration(seconds: 25),
    void Function(String languageCode)? onDownloadingModel,
  }) async {
    if (onDevice.supportsLanguagePair(sourceLanguageCode, targetLanguageCode)) {
      return onDevice.translate(
        text: text,
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        timeout: timeout,
        onDownloadingModel: onDownloadingModel,
      );
    }
    if (hasCloudFallback &&
        cloud!.supportsLanguagePair(sourceLanguageCode, targetLanguageCode)) {
      return cloud!.translate(
        text: text,
        sourceLanguageCode: sourceLanguageCode,
        targetLanguageCode: targetLanguageCode,
        timeout: timeout,
        onDownloadingModel: onDownloadingModel,
      );
    }
    throw TranslationException(
      TranslationFailureCode.unsupportedLanguage,
      'Traducerea nu este disponibilă pentru perechea $sourceLanguageCode ↔ $targetLanguageCode. Coser nu substituie automat cu engleza.',
      diagnosticDetail: 'unsupported:$sourceLanguageCode->$targetLanguageCode',
    );
  }

  @override
  Future<void> dispose() async {
    await onDevice.dispose();
    await cloud?.dispose();
  }
}
