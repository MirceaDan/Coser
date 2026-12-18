import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

enum TtsFailureCode {
  missingVoiceData,
  unsupportedLocale,
  initializationFailed,
  playbackFailed,
}

enum TtsAvailabilityStatus {
  available,
  missingVoiceData,
  unsupportedLocale,
  engineUnavailable,
}

class TtsVoiceAvailability {
  const TtsVoiceAvailability({
    required this.status,
    required this.requestedLocale,
    this.resolvedLocale,
    this.recommendedEngine,
    this.defaultEngine,
    this.installedEngines = const <String>[],
    this.hasOfflineVoice = false,
    this.canInstallVoiceData = false,
  });

  final TtsAvailabilityStatus status;
  final String requestedLocale;
  final String? resolvedLocale;
  final String? recommendedEngine;
  final String? defaultEngine;
  final List<String> installedEngines;
  final bool hasOfflineVoice;
  final bool canInstallVoiceData;

  bool get isAvailable => status == TtsAvailabilityStatus.available;
}

class TextToSpeechException implements Exception {
  const TextToSpeechException(
    this.message, {
    this.code = TtsFailureCode.playbackFailed,
    this.requestedLocale,
    this.canInstallVoiceData = false,
    this.recommendedEngine,
  });

  final String message;
  final TtsFailureCode code;
  final String? requestedLocale;
  final bool canInstallVoiceData;
  final String? recommendedEngine;

  @override
  String toString() =>
      'TextToSpeechException($code, locale=$requestedLocale): $message';
}

/// Replaceable interface for speech synthesis (TTS).
abstract class TextToSpeechService {
  Future<Set<String>> getAvailableLocales();

  /// Checks voice availability for [bcp47Locale], distinguishing installed
  /// voices from missing voice packs and unsupported locales.
  Future<TtsVoiceAvailability> checkLocaleAvailability(String bcp47Locale);

  /// Speaks [text] in [bcp47Locale]. Completes when playback finishes or is stopped.
  /// Never silently falls back to English or another language.
  Future<void> speak({required String text, required String bcp47Locale});

  Future<void> stop();

  /// Opens Android TTS voice-data installation (or TTS settings fallback).
  Future<bool> openInstallVoiceData({String? enginePackage});

  /// Opens platform Text-to-Speech settings.
  Future<bool> openTtsSettings();

  bool get isSpeaking;
  Future<void> dispose();
}

class DeviceTextToSpeechService implements TextToSpeechService {
  DeviceTextToSpeechService({FlutterTts? tts, MethodChannel? supportChannel})
    : _tts = tts ?? FlutterTts(),
      _supportChannel =
          supportChannel ?? const MethodChannel('com.coser/tts_support');

  final FlutterTts _tts;
  final MethodChannel _supportChannel;

  bool _initialized = false;
  bool _speaking = false;
  int _speakGeneration = 0;
  String? _activeEngine;
  Completer<void>? _speakCompleter;
  int? _completerGeneration;

  @override
  bool get isSpeaking => _speaking;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  bool get _supportsNativeTtsChannel => _isAndroid || _isIos;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    try {
      await _tts.awaitSpeakCompletion(false);
      if (_isIos) {
        try {
          await _tts.setSharedInstance(true);
        } catch (_) {
          // Non-fatal in unit tests or unsupported hosts.
        }
      }
      await _applySpeechDefaults();

      _tts.setStartHandler(() {
        _speaking = true;
      });
      _tts.setCompletionHandler(() {
        _completeCurrentUtterance();
      });
      _tts.setCancelHandler(() {
        _completeCurrentUtterance();
      });
      _tts.setErrorHandler((dynamic msg) {
        final gen = _completerGeneration;
        _speaking = false;
        developer.log(
          'TTS playback error callback (engine=$_activeEngine): $msg',
          name: 'Coser.TTS',
        );
        if (_speakCompleter != null &&
            !_speakCompleter!.isCompleted &&
            gen == _speakGeneration) {
          _speakCompleter!.completeError(
            const TextToSpeechException(
              'Nu s-a putut reda sinteza vocală pe acest dispozitiv. Textul tradus rămâne afișat.',
              code: TtsFailureCode.playbackFailed,
            ),
          );
        }
      });

      if (_isAndroid) {
        try {
          final dynamic defEngine = await _tts.getDefaultEngine;
          if (defEngine is String && defEngine.isNotEmpty) {
            _activeEngine = defEngine;
          }
        } catch (_) {
          // Non-fatal; default engine remains active.
        }
      }

      _initialized = true;
    } catch (e) {
      developer.log('TTS initialization failed: $e', name: 'Coser.TTS');
      throw const TextToSpeechException(
        'Motorul de sinteză vocală (TTS) nu a putut fi inițializat pe acest dispozitiv.',
        code: TtsFailureCode.initializationFailed,
      );
    }
  }

  Future<void> _applySpeechDefaults() async {
    await _tts.setVolume(1.0);
    await _tts.setSpeechRate(0.48); // Clear, calm clinical pacing
    await _tts.setPitch(1.0);
  }

  void _completeCurrentUtterance() {
    _speaking = false;
    if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
      _speakCompleter!.complete();
    }
  }

  static bool _isTruthyAvailability(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw >= 0;
    return false;
  }

  static String _normalizeLocale(String locale) =>
      locale.trim().replaceAll('_', '-');

  static String _baseLanguage(String locale) =>
      _normalizeLocale(locale).split('-').first.toLowerCase();

  /// Builds strictly same-language locale candidates so regional variants
  /// (e.g. de-AT -> de-DE -> de, or ro-RO -> ro) resolve cleanly without ever
  /// falling back to an unrelated language.
  static List<String> buildSameLanguageCandidates(String bcp47Locale) {
    final normalized = _normalizeLocale(bcp47Locale);
    final base = _baseLanguage(normalized);
    final candidates = <String>[normalized];

    const primaryRegionByLang = <String, String>{
      'ro': 'ro-RO',
      'en': 'en-US',
      'de': 'de-DE',
      'es': 'es-ES',
      'fr': 'fr-FR',
      'it': 'it-IT',
      'pt': 'pt-PT',
      'nl': 'nl-NL',
      'ar': 'ar-SA',
      'zh': 'zh-CN',
      'pl': 'pl-PL',
      'hu': 'hu-HU',
      'uk': 'uk-UA',
      'ru': 'ru-RU',
      'tr': 'tr-TR',
      'bg': 'bg-BG',
      'el': 'el-GR',
      'cs': 'cs-CZ',
      'sk': 'sk-SK',
      'sv': 'sv-SE',
      'da': 'da-DK',
      'fi': 'fi-FI',
      'nb': 'nb-NO',
      'no': 'nb-NO',
      'hr': 'hr-HR',
      'sr': 'sr-RS',
      'ja': 'ja-JP',
      'ko': 'ko-KR',
      'hi': 'hi-IN',
      'vi': 'vi-VN',
      'th': 'th-TH',
      'id': 'id-ID',
    };

    final primaryRegion = primaryRegionByLang[base];
    if (primaryRegion != null &&
        primaryRegion.toLowerCase() != normalized.toLowerCase()) {
      candidates.add(primaryRegion);
    }
    if (base.isNotEmpty && base != normalized.toLowerCase()) {
      candidates.add(base);
    }
    return candidates;
  }

  @override
  Future<Set<String>> getAvailableLocales() async {
    try {
      await _ensureInitialized();
      final result = <String>{};
      final dynamic rawLangs = await _tts.getLanguages;
      if (rawLangs is List) {
        for (final item in rawLangs) {
          final tag = _normalizeLocale(item.toString());
          if (tag.isNotEmpty) result.add(tag);
        }
      }
      try {
        final dynamic rawVoices = await _tts.getVoices;
        if (rawVoices is List) {
          for (final item in rawVoices) {
            if (item is Map && item['locale'] != null) {
              final tag = _normalizeLocale(item['locale'].toString());
              if (tag.isNotEmpty) result.add(tag);
            }
          }
        }
      } catch (_) {
        // Some OEM engines return null for getVoices.
      }
      return result;
    } catch (_) {
      return <String>{};
    }
  }

  Future<TtsVoiceAvailability?> _diagnoseNativeLocale(
    String bcp47Locale,
  ) async {
    if (!_supportsNativeTtsChannel) return null;
    try {
      final raw = await _supportChannel.invokeMapMethod<String, dynamic>(
        'diagnoseLocale',
        <String, dynamic>{
          'locale': _normalizeLocale(bcp47Locale),
          if (_activeEngine != null) 'engine': _activeEngine,
        },
      );
      if (raw == null) return null;
      final statusStr = raw['status'] as String? ?? 'notSupported';
      final status = switch (statusStr) {
        'available' => TtsAvailabilityStatus.available,
        'missingData' => TtsAvailabilityStatus.missingVoiceData,
        'engineUnavailable' => TtsAvailabilityStatus.engineUnavailable,
        _ => TtsAvailabilityStatus.unsupportedLocale,
      };
      final installed = (raw['installedEngines'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false);
      return TtsVoiceAvailability(
        status: status,
        requestedLocale: _normalizeLocale(bcp47Locale),
        resolvedLocale: raw['resolvedLocale'] as String?,
        recommendedEngine: raw['recommendedEngine'] as String?,
        defaultEngine: raw['defaultEngine'] as String?,
        installedEngines: installed,
        hasOfflineVoice: raw['hasOfflineVoice'] == true,
        canInstallVoiceData: raw['canInstallData'] == true,
      );
    } catch (e) {
      developer.log(
        'Native TTS diagnoseLocale unavailable: $e',
        name: 'Coser.TTS',
      );
      return null;
    }
  }

  @override
  Future<TtsVoiceAvailability> checkLocaleAvailability(
    String bcp47Locale,
  ) async {
    await _ensureInitialized();
    final normalized = _normalizeLocale(bcp47Locale);
    final candidates = buildSameLanguageCandidates(normalized);

    for (final cand in candidates) {
      try {
        final dynamic avail = await _tts.isLanguageAvailable(cand);
        if (_isTruthyAvailability(avail)) {
          return TtsVoiceAvailability(
            status: TtsAvailabilityStatus.available,
            requestedLocale: normalized,
            resolvedLocale: cand,
            recommendedEngine: _activeEngine,
            defaultEngine: _activeEngine,
            hasOfflineVoice: true,
          );
        }
      } catch (_) {
        // Continue checking next same-language candidate.
      }
    }

    final nativeDiag = await _diagnoseNativeLocale(normalized);
    if (nativeDiag != null) {
      return nativeDiag;
    }

    return TtsVoiceAvailability(
      status: TtsAvailabilityStatus.missingVoiceData,
      requestedLocale: normalized,
      canInstallVoiceData: _supportsNativeTtsChannel,
    );
  }

  Future<String?> _findMatchingLocaleOnActiveEngine(String bcp47Locale) async {
    final candidates = buildSameLanguageCandidates(bcp47Locale);
    for (final cand in candidates) {
      try {
        final dynamic avail = await _tts.isLanguageAvailable(cand);
        if (_isTruthyAvailability(avail)) {
          return cand;
        }
      } catch (_) {
        // Try next same-language candidate.
      }
    }

    final base = _baseLanguage(bcp47Locale);
    try {
      final dynamic rawVoices = await _tts.getVoices;
      if (rawVoices is List) {
        String? firstMatch;
        for (final item in rawVoices) {
          if (item is Map && item['locale'] != null) {
            final vLocale = _normalizeLocale(item['locale'].toString());
            if (_baseLanguage(vLocale) == base) {
              if (vLocale.toLowerCase() ==
                  _normalizeLocale(bcp47Locale).toLowerCase()) {
                return vLocale;
              }
              firstMatch ??= vLocale;
            }
          }
        }
        if (firstMatch != null) return firstMatch;
      }
    } catch (_) {
      // Ignore voice enumeration errors.
    }
    return null;
  }

  @override
  Future<void> speak({
    required String text,
    required String bcp47Locale,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    await _ensureInitialized();
    final normalized = _normalizeLocale(bcp47Locale);

    // Stop any prior utterance cleanly and advance generation so stale
    // callbacks from a previous utterance can never affect this one.
    await stop();
    final generation = ++_speakGeneration;

    String? selectedLocale = await _findMatchingLocaleOnActiveEngine(
      normalized,
    );

    if (selectedLocale == null) {
      final diag = await _diagnoseNativeLocale(normalized);
      developer.log(
        'TTS lookup miss on active engine ($_activeEngine) for $normalized: '
        'diagStatus=${diag?.status}, recEngine=${diag?.recommendedEngine}, '
        'resolved=${diag?.resolvedLocale}, engines=${diag?.installedEngines}',
        name: 'Coser.TTS',
      );

      if (diag != null &&
          diag.status == TtsAvailabilityStatus.available &&
          diag.recommendedEngine != null &&
          diag.recommendedEngine != _activeEngine &&
          _isAndroid) {
        // Automatically switch to an installed engine (e.g. Google TTS) that
        // has a working voice for the requested language.
        try {
          await _tts.setEngine(diag.recommendedEngine!);
          _activeEngine = diag.recommendedEngine;
          await _applySpeechDefaults();
          selectedLocale =
              diag.resolvedLocale ??
              await _findMatchingLocaleOnActiveEngine(normalized) ??
              normalized;
          developer.log(
            'Switched TTS engine to $_activeEngine for $normalized ($selectedLocale)',
            name: 'Coser.TTS',
          );
        } catch (e) {
          developer.log(
            'Failed switching TTS engine to ${diag.recommendedEngine}: $e',
            name: 'Coser.TTS',
          );
        }
      } else if (diag != null &&
          diag.status == TtsAvailabilityStatus.available &&
          diag.resolvedLocale != null) {
        selectedLocale = diag.resolvedLocale;
      }

      if (selectedLocale == null) {
        if (diag?.status == TtsAvailabilityStatus.engineUnavailable) {
          throw TextToSpeechException(
            'Motorul de sinteză vocală (TTS) nu este disponibil pe dispozitiv. Textul tradus rămâne afișat.',
            code: TtsFailureCode.initializationFailed,
            requestedLocale: normalized,
            canInstallVoiceData:
                diag?.canInstallVoiceData ?? _supportsNativeTtsChannel,
          );
        }
        if (diag?.status == TtsAvailabilityStatus.unsupportedLocale) {
          throw TextToSpeechException(
            'Motorul TTS instalat nu suportă limba $normalized. Textul tradus rămâne afișat pe ecran.',
            code: TtsFailureCode.unsupportedLocale,
            requestedLocale: normalized,
            canInstallVoiceData:
                diag?.canInstallVoiceData ?? _supportsNativeTtsChannel,
            recommendedEngine: diag?.recommendedEngine,
          );
        }
        final missingVoiceMsg = _isIos
            ? 'Nu există voce TTS instalată pentru limba $normalized. Deschideți Setări → Accesibilitate → Conținut rostit → Voci pentru a descărca pachetul vocal.'
            : 'Nu există voce TTS instalată pentru limba $normalized. Apăsați „Instalează voce” pentru a descărca pachetul vocal.';
        throw TextToSpeechException(
          missingVoiceMsg,
          code: TtsFailureCode.missingVoiceData,
          requestedLocale: normalized,
          canInstallVoiceData:
              diag?.canInstallVoiceData ?? _supportsNativeTtsChannel,
          recommendedEngine: diag?.recommendedEngine,
        );
      }
    }

    if (generation != _speakGeneration) return;

    final dynamic langResult = await _tts.setLanguage(selectedLocale);
    if (langResult == 0) {
      developer.log(
        'TTS setLanguage($selectedLocale) returned 0 on engine=$_activeEngine',
        name: 'Coser.TTS',
      );
      throw TextToSpeechException(
        'Nu există voce TTS instalată pentru limba $normalized. Textul tradus rămâne afișat pe ecran.',
        code: TtsFailureCode.missingVoiceData,
        requestedLocale: normalized,
        canInstallVoiceData: _supportsNativeTtsChannel,
        recommendedEngine: _activeEngine,
      );
    }

    if (generation != _speakGeneration) return;

    _speaking = true;
    final completer = Completer<void>();
    _speakCompleter = completer;
    _completerGeneration = generation;

    developer.log(
      'TTS speaking locale=$selectedLocale (requested=$normalized, engine=$_activeEngine)',
      name: 'Coser.TTS',
    );

    final dynamic result = await _tts.speak(trimmed);
    if (generation != _speakGeneration) return;
    if (result != 1 && _speaking) {
      _speaking = false;
      if (!completer.isCompleted) {
        completer.complete();
      }
      throw TextToSpeechException(
        'Redarea audio a eșuat pentru $selectedLocale. Textul tradus rămâne afișat.',
        code: TtsFailureCode.playbackFailed,
        requestedLocale: normalized,
      );
    }

    if (!completer.isCompleted) {
      await completer.future.timeout(
        const Duration(seconds: 45),
        onTimeout: () {
          if (_completerGeneration == generation) {
            _speaking = false;
          }
        },
      );
    }
  }

  @override
  Future<void> stop() async {
    _speakGeneration++;
    _speaking = false;
    if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
      _speakCompleter!.complete();
    }
    if (_initialized) {
      try {
        await _tts.stop();
      } catch (_) {
        // Ignore stop errors on uninitialized engines.
      }
    }
  }

  @override
  Future<bool> openInstallVoiceData({String? enginePackage}) async {
    if (!_supportsNativeTtsChannel) return false;
    try {
      final opened = await _supportChannel.invokeMethod<bool>(
        'openInstallTtsData',
        <String, dynamic>{'engine': ?enginePackage},
      );
      return opened == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openTtsSettings() async {
    if (!_supportsNativeTtsChannel) return false;
    try {
      final opened = await _supportChannel.invokeMethod<bool>(
        'openTtsSettings',
      );
      return opened == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
  }
}
