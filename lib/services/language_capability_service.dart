import '../models/country_language.dart';
import '../models/language_capability.dart';
import 'country_language_service.dart';

/// Authoritative language capability registry.
/// Dynamically determines whether full speech-to-speech, text-only, or no
/// translation pipeline is available for any language without silently
/// substituting English or another language.
abstract class LanguageCapabilityService {
  LanguageCapability assessLanguage(
    LanguageRecord language, {
    String? bcp47Override,
    Set<String>? deviceAsrLocales,
    Set<String>? deviceTtsLocales,
    bool cloudTranslationConfigured = false,
  });

  /// All ISO 639-1 codes supported by Google ML Kit on-device translation.
  Set<String> get mlKitSupportedLanguageCodes;

  /// Automatically resolves the best-supported BCP-47 locale for a language,
  /// preferring a country-appropriate regional variant when supported by the
  /// device's actual ASR/TTS providers, without requiring manual variant selection.
  String resolveBestLocale(
    LanguageRecord language, {
    CountryRecord? country,
    Set<String>? deviceAsrLocales,
    Set<String>? deviceTtsLocales,
  });

  /// Resolves the best BCP-47 locale specifically for Text-to-Speech,
  /// independently of speech-recognition locales, strictly within the same
  /// language (never substituting an unrelated language).
  String resolveBestTtsLocale(
    LanguageRecord language, {
    String? preferredBcp47,
    CountryRecord? country,
    Set<String>? deviceTtsLocales,
  });
}

class DefaultLanguageCapabilityService implements LanguageCapabilityService {
  DefaultLanguageCapabilityService(this._countryLanguageService);

  final CountryLanguageService _countryLanguageService;

  /// Complete set of 59 languages supported by Google ML Kit On-Device Translation
  /// (verified against google_mlkit_translation TranslateLanguage enum).
  static const Set<String> _mlKitLanguages = <String>{
    'af',
    'sq',
    'ar',
    'be',
    'bg',
    'bn',
    'ca',
    'zh',
    'hr',
    'cs',
    'da',
    'nl',
    'en',
    'eo',
    'et',
    'fi',
    'fr',
    'gl',
    'ka',
    'de',
    'el',
    'gu',
    'ht',
    'he',
    'hi',
    'hu',
    'is',
    'id',
    'ga',
    'it',
    'ja',
    'kn',
    'ko',
    'lv',
    'lt',
    'mk',
    'ms',
    'mt',
    'mr',
    'no',
    'nb',
    'fa',
    'pl',
    'pt',
    'ro',
    'ru',
    'sk',
    'sl',
    'es',
    'sw',
    'sv',
    'tl',
    'ta',
    'te',
    'th',
    'tr',
    'uk',
    'ur',
    'vi',
    'cy',
  };

  /// Languages with broad Android/iOS platform ASR support (used as baseline
  /// before live device locale inspection refines the list).
  static const Set<String> _baselineAsrLanguages = <String>{
    'af',
    'ar',
    'bg',
    'bn',
    'ca',
    'cs',
    'da',
    'de',
    'el',
    'en',
    'es',
    'et',
    'eu',
    'fa',
    'fi',
    'fil',
    'fr',
    'gl',
    'gu',
    'he',
    'hi',
    'hr',
    'hu',
    'id',
    'is',
    'it',
    'ja',
    'kn',
    'ko',
    'lt',
    'lv',
    'mk',
    'ml',
    'mr',
    'ms',
    'nb',
    'nl',
    'no',
    'pl',
    'pt',
    'ro',
    'ru',
    'sk',
    'sl',
    'sq',
    'sr',
    'sv',
    'sw',
    'ta',
    'te',
    'th',
    'tr',
    'uk',
    'ur',
    'vi',
    'zh',
  };

  /// Languages with broad Android/iOS platform TTS voice support.
  static const Set<String> _baselineTtsLanguages = <String>{
    'ar',
    'bg',
    'bn',
    'ca',
    'cs',
    'da',
    'de',
    'el',
    'en',
    'es',
    'et',
    'fi',
    'fil',
    'fr',
    'gu',
    'he',
    'hi',
    'hr',
    'hu',
    'id',
    'it',
    'ja',
    'kn',
    'ko',
    'lt',
    'lv',
    'ml',
    'mr',
    'ms',
    'nb',
    'nl',
    'no',
    'pl',
    'pt',
    'ro',
    'ru',
    'sk',
    'sl',
    'sq',
    'sr',
    'sv',
    'sw',
    'ta',
    'te',
    'th',
    'tr',
    'uk',
    'ur',
    'vi',
    'zh',
  };

  /// Initial validation target languages covered by automated pipeline tests.
  static const Set<String> _automatedTestedLanguages = <String>{
    'ro',
    'en',
    'de',
    'es',
  };

  @override
  Set<String> get mlKitSupportedLanguageCodes => _mlKitLanguages;

  @override
  String resolveBestLocale(
    LanguageRecord language, {
    CountryRecord? country,
    Set<String>? deviceAsrLocales,
    Set<String>? deviceTtsLocales,
  }) {
    final code = language.code.toLowerCase();
    final candidates = <String>[
      if (country != null) '$code-${country.iso2.toUpperCase()}',
      language.defaultBcp47,
      for (final v in language.variants) v.bcp47,
    ];

    // Deduplicate while preserving priority order.
    final seen = <String>{};
    final ordered = <String>[];
    for (final c in candidates) {
      final norm = c.replaceAll('_', '-');
      if (seen.add(norm.toLowerCase())) {
        ordered.add(norm);
      }
    }

    // If live device locales are known, pick the highest-priority variant
    // supported by both ASR and TTS, then by ASR or TTS individually.
    if (deviceAsrLocales != null || deviceTtsLocales != null) {
      final asrNorm =
          deviceAsrLocales
              ?.map((e) => e.toLowerCase().replaceAll('_', '-'))
              .toSet() ??
          const <String>{};
      final ttsNorm =
          deviceTtsLocales
              ?.map((e) => e.toLowerCase().replaceAll('_', '-'))
              .toSet() ??
          const <String>{};

      if (asrNorm.isNotEmpty && ttsNorm.isNotEmpty) {
        for (final cand in ordered) {
          final low = cand.toLowerCase();
          if (asrNorm.contains(low) && ttsNorm.contains(low)) {
            return cand;
          }
        }
      }
      if (asrNorm.isNotEmpty) {
        for (final cand in ordered) {
          if (asrNorm.contains(cand.toLowerCase())) {
            return cand;
          }
        }
      }
      if (ttsNorm.isNotEmpty) {
        for (final cand in ordered) {
          if (ttsNorm.contains(cand.toLowerCase())) {
            return cand;
          }
        }
      }
    }

    // Without live device locale data, prefer a known country variant if listed.
    if (country != null) {
      final countryTag = '$code-${country.iso2.toUpperCase()}'.toLowerCase();
      for (final v in language.variants) {
        if (v.bcp47.toLowerCase() == countryTag) {
          return v.bcp47;
        }
      }
    }

    return language.defaultBcp47;
  }

  @override
  String resolveBestTtsLocale(
    LanguageRecord language, {
    String? preferredBcp47,
    CountryRecord? country,
    Set<String>? deviceTtsLocales,
  }) {
    final code = language.code.toLowerCase();
    final candidates = <String>[
      if (preferredBcp47 != null && preferredBcp47.trim().isNotEmpty)
        preferredBcp47,
      if (country != null) '$code-${country.iso2.toUpperCase()}',
      language.defaultBcp47,
      for (final v in language.variants) v.bcp47,
    ];

    final seen = <String>{};
    final ordered = <String>[];
    for (final c in candidates) {
      final norm = c.replaceAll('_', '-');
      if (seen.add(norm.toLowerCase())) {
        ordered.add(norm);
      }
    }

    if (deviceTtsLocales != null && deviceTtsLocales.isNotEmpty) {
      final normalizedByLower = <String, String>{};
      for (final raw in deviceTtsLocales) {
        final norm = raw.replaceAll('_', '-');
        normalizedByLower[norm.toLowerCase()] = norm;
      }

      // 1. Exact candidate match (country variant -> default -> other variants).
      for (final cand in ordered) {
        final match = normalizedByLower[cand.toLowerCase()];
        if (match != null) return match;
      }

      // 2. Any installed TTS locale strictly for the same base language.
      for (final entry in normalizedByLower.entries) {
        if (entry.key == code || entry.key.startsWith('$code-')) {
          return entry.value;
        }
      }
    }

    // Without live device TTS data, prefer a known country variant if listed.
    if (country != null) {
      final countryTag = '$code-${country.iso2.toUpperCase()}'.toLowerCase();
      for (final v in language.variants) {
        if (v.bcp47.toLowerCase() == countryTag) {
          return v.bcp47;
        }
      }
    }

    return language.defaultBcp47;
  }

  @override
  LanguageCapability assessLanguage(
    LanguageRecord language, {
    String? bcp47Override,
    Set<String>? deviceAsrLocales,
    Set<String>? deviceTtsLocales,
    bool cloudTranslationConfigured = false,
  }) {
    final code = language.code.toLowerCase();
    final bcp47 = bcp47Override ?? language.defaultBcp47;

    final hasOnDeviceMt = _mlKitLanguages.contains(code);
    final hasTranslation = hasOnDeviceMt || cloudTranslationConfigured;

    final asrAvailable = deviceAsrLocales != null
        ? _matchesLocaleSet(code, bcp47, deviceAsrLocales)
        : _baselineAsrLanguages.contains(code);

    final ttsAvailable = deviceTtsLocales != null
        ? _matchesLocaleSet(code, bcp47, deviceTtsLocales)
        : _baselineTtsLanguages.contains(code);

    final translationMode = hasOnDeviceMt && cloudTranslationConfigured
        ? ProcessingMode.hybrid
        : hasOnDeviceMt
        ? ProcessingMode.onDevice
        : cloudTranslationConfigured
        ? ProcessingMode.cloud
        : ProcessingMode.unavailable;

    final limitations = <String>[];
    if (!hasTranslation) {
      limitations.add(
        'Traducerea automată nu este disponibilă pentru ${language.nameRo} ($code). Nu se va înlocui automat cu engleza.',
      );
    }
    if (hasTranslation && !asrAvailable) {
      limitations.add(
        'Recunoașterea vocală (ASR) nu este disponibilă pe acest dispozitiv pentru ${language.nameRo}. Medicul poate traduce spre pacient sau folosi frazele de urgență.',
      );
    }
    if (hasTranslation && !ttsAvailable) {
      limitations.add(
        'Sinteza vocală (TTS) nu este instalată pentru ${language.nameRo}. Traducerea va fi afișată ca text mare pe ecran.',
      );
    }
    if (hasOnDeviceMt && code != 'ro') {
      limitations.add(
        'Necesită descărcarea pachetului offline ML Kit (ro ↔ $code) la prima utilizare (~30 MB).',
      );
    }

    final requiredPacks = <String>[];
    if (hasOnDeviceMt && code != 'ro') {
      requiredPacks.add('mlkit-ro');
      requiredPacks.add('mlkit-$code');
    }

    final testedStatus = _automatedTestedLanguages.contains(code)
        ? TestedStatus.verifiedAutomated
        : TestedStatus.untested;

    return LanguageCapability(
      languageCode: code,
      bcp47: bcp47,
      countryCodes: _countryLanguageService.countryCodesForLanguage(code),
      asrAvailable: asrAvailable,
      translationAvailable: hasTranslation,
      ttsAvailable: ttsAvailable,
      asrMode: asrAvailable
          ? ProcessingMode.hybrid
          : ProcessingMode.unavailable,
      translationMode: translationMode,
      ttsMode: ttsAvailable
          ? ProcessingMode.onDevice
          : ProcessingMode.unavailable,
      regionalVariants: language.variants
          .map((v) => v.bcp47)
          .toList(growable: false),
      requiredLanguagePacks: requiredPacks,
      testedStatus: testedStatus,
      knownLimitations: limitations,
    );
  }

  static bool _matchesLocaleSet(
    String code,
    String bcp47,
    Set<String> locales,
  ) {
    final normalizedBcp = bcp47.toLowerCase().replaceAll('_', '-');
    for (final raw in locales) {
      final norm = raw.toLowerCase().replaceAll('_', '-');
      if (norm == normalizedBcp || norm == code || norm.startsWith('$code-')) {
        return true;
      }
    }
    return false;
  }
}
