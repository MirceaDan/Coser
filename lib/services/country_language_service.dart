import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/country_language.dart';

/// Replaceable interface for country and language dataset queries.
abstract class CountryLanguageService {
  Future<void> initialize();
  List<CountryRecord> get allCountries;
  List<LanguageRecord> get allLanguages;
  List<WorldMapPolygon> get mapPolygons;

  CountryRecord? findCountryByIso2(String iso2);
  LanguageRecord? findLanguageByCode(String code);
  List<CountryRecord> searchCountries(String query);
  List<LanguageRecord> searchLanguages(String query);
  List<LanguageRecord> languagesForCountry(CountryRecord country);
  List<String> countryCodesForLanguage(String languageCode);
}

class AssetCountryLanguageService implements CountryLanguageService {
  AssetCountryLanguageService({AssetBundle? bundle})
    : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  bool _initialized = false;

  List<CountryRecord> _countries = const <CountryRecord>[];
  Map<String, CountryRecord> _countryByIso2 = const <String, CountryRecord>{};
  Map<String, LanguageRecord> _languageByCode =
      const <String, LanguageRecord>{};
  List<LanguageRecord> _languages = const <LanguageRecord>[];
  List<WorldMapPolygon> _polygons = const <WorldMapPolygon>[];
  Map<String, List<String>> _countriesByLang = const <String, List<String>>{};

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    final clJsonStr = await _bundle.loadString(
      'assets/data/countries_languages.json',
    );
    final mapJsonStr = await _bundle.loadString('assets/data/world_map.json');

    final clData = jsonDecode(clJsonStr) as Map<String, dynamic>;
    final mapData = jsonDecode(mapJsonStr) as Map<String, dynamic>;

    final rawCountries = clData['countries'] as List<dynamic>;
    final rawLanguages = clData['languages'] as Map<String, dynamic>;
    final rawFeatures = mapData['features'] as List<dynamic>;

    _countries = rawCountries
        .map((e) => CountryRecord.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    _countryByIso2 = {for (final c in _countries) c.iso2: c};

    _languageByCode = {
      for (final entry in rawLanguages.entries)
        entry.key: LanguageRecord.fromJson(entry.value as Map<String, dynamic>),
    };
    _languages = _languageByCode.values.toList(growable: false)
      ..sort((a, b) => a.nameRo.compareTo(b.nameRo));

    _polygons = rawFeatures
        .map((e) => WorldMapPolygon.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);

    final byLang = <String, List<String>>{};
    for (final country in _countries) {
      for (final assoc in country.languages) {
        byLang
            .putIfAbsent(assoc.languageCode, () => <String>[])
            .add(country.iso2);
      }
    }
    _countriesByLang = byLang;
    _initialized = true;
  }

  @override
  List<CountryRecord> get allCountries => _countries;

  @override
  List<LanguageRecord> get allLanguages => _languages;

  @override
  List<WorldMapPolygon> get mapPolygons => _polygons;

  @override
  CountryRecord? findCountryByIso2(String iso2) =>
      _countryByIso2[iso2.toUpperCase()];

  @override
  LanguageRecord? findLanguageByCode(String code) =>
      _languageByCode[code.toLowerCase()];

  @override
  List<CountryRecord> searchCountries(String query) {
    final q = _normalize(query);
    if (q.isEmpty) return _countries;
    return _countries
        .where((c) {
          return _normalize(c.nameRo).contains(q) ||
              _normalize(c.nameEn).contains(q) ||
              c.iso2.toLowerCase() == q ||
              c.iso3.toLowerCase() == q;
        })
        .toList(growable: false);
  }

  @override
  List<LanguageRecord> searchLanguages(String query) {
    final q = _normalize(query);
    if (q.isEmpty) return _languages;
    return _languages
        .where((l) {
          return _normalize(l.nameRo).contains(q) ||
              _normalize(l.nameEn).contains(q) ||
              _normalize(l.autonym).contains(q) ||
              l.code.toLowerCase() == q ||
              l.defaultBcp47.toLowerCase() == q;
        })
        .toList(growable: false);
  }

  @override
  List<LanguageRecord> languagesForCountry(CountryRecord country) {
    final result = <LanguageRecord>[];
    for (final assoc in country.languages) {
      final lang = _languageByCode[assoc.languageCode];
      if (lang != null) {
        result.add(lang);
      }
    }
    return result;
  }

  @override
  List<String> countryCodesForLanguage(String languageCode) =>
      _countriesByLang[languageCode.toLowerCase()] ?? const <String>[];

  static String _normalize(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll('ă', 'a')
        .replaceAll('â', 'a')
        .replaceAll('î', 'i')
        .replaceAll('ș', 's')
        .replaceAll('ş', 's')
        .replaceAll('ț', 't')
        .replaceAll('ţ', 't')
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ü', 'u')
        .replaceAll('ö', 'o')
        .replaceAll('ä', 'a')
        .replaceAll('ñ', 'n');
  }
}
