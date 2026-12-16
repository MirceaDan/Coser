/// Domain models for ISO 3166-1 countries/territories, CLDR language associations,
/// regional BCP-47 variants, and vector world map polygons.
class LanguageVariant {
  const LanguageVariant({
    required this.bcp47,
    required this.labelEn,
    required this.labelRo,
  });

  final String bcp47;
  final String labelEn;
  final String labelRo;

  factory LanguageVariant.fromJson(Map<String, dynamic> json) {
    return LanguageVariant(
      bcp47: json['bcp47'] as String,
      labelEn: json['labelEn'] as String,
      labelRo: json['labelRo'] as String,
    );
  }
}

class LanguageRecord {
  const LanguageRecord({
    required this.code,
    required this.defaultBcp47,
    required this.nameRo,
    required this.nameEn,
    required this.autonym,
    this.variants = const <LanguageVariant>[],
  });

  final String code;
  final String defaultBcp47;
  final String nameRo;
  final String nameEn;
  final String autonym;
  final List<LanguageVariant> variants;

  factory LanguageRecord.fromJson(Map<String, dynamic> json) {
    final rawVariants = json['variants'] as List<dynamic>? ?? const <dynamic>[];
    return LanguageRecord(
      code: json['code'] as String,
      defaultBcp47: json['defaultBcp47'] as String,
      nameRo: json['nameRo'] as String,
      nameEn: json['nameEn'] as String,
      autonym: json['autonym'] as String,
      variants: rawVariants
          .map((e) => LanguageVariant.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

enum LanguageOfficialStatus {
  official,
  deFactoOfficial,
  officialRegional,
  officialMinority,
  spoken;

  static LanguageOfficialStatus fromCldr(String raw) {
    switch (raw) {
      case 'official':
        return LanguageOfficialStatus.official;
      case 'de_facto_official':
        return LanguageOfficialStatus.deFactoOfficial;
      case 'official_regional':
        return LanguageOfficialStatus.officialRegional;
      case 'official_minority':
        return LanguageOfficialStatus.officialMinority;
      default:
        return LanguageOfficialStatus.spoken;
    }
  }

  String get labelRo {
    switch (this) {
      case LanguageOfficialStatus.official:
        return 'Oficială';
      case LanguageOfficialStatus.deFactoOfficial:
        return 'Oficială (de facto)';
      case LanguageOfficialStatus.officialRegional:
        return 'Regională oficială';
      case LanguageOfficialStatus.officialMinority:
        return 'Minoritate oficială';
      case LanguageOfficialStatus.spoken:
        return 'Vorbită frecvent';
    }
  }
}

class CountryLanguageAssociation {
  const CountryLanguageAssociation({
    required this.languageCode,
    required this.status,
    required this.populationPercent,
  });

  final String languageCode;
  final LanguageOfficialStatus status;
  final double populationPercent;

  factory CountryLanguageAssociation.fromJson(Map<String, dynamic> json) {
    return CountryLanguageAssociation(
      languageCode: json['code'] as String,
      status: LanguageOfficialStatus.fromCldr(
        json['status'] as String? ?? 'spoken',
      ),
      populationPercent: (json['percent'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class CountryRecord {
  const CountryRecord({
    required this.iso2,
    required this.iso3,
    required this.nameRo,
    required this.nameEn,
    required this.flag,
    required this.lon,
    required this.lat,
    required this.hasPolygon,
    required this.languages,
  });

  final String iso2;
  final String iso3;
  final String nameRo;
  final String nameEn;
  final String flag;
  final double lon;
  final double lat;
  final bool hasPolygon;
  final List<CountryLanguageAssociation> languages;

  /// Returns only the country's primary official languages (official & de facto
  /// official), excluding regional spoken dialects (e.g. gsw when de is official)
  /// and non-official foreign languages. Falls back to the primary spoken language
  /// only for remote/uninhabited territories with no official language in CLDR.
  List<CountryLanguageAssociation> get primaryOfficialLanguages {
    final codes = languages.map((l) => l.languageCode).toSet();
    final official = languages
        .where((l) {
          if (l.languageCode == 'und') return false;
          // Exclude Swiss German dialect when Standard German is already official.
          if (l.languageCode == 'gsw' && codes.contains('de')) return false;
          if (l.status == LanguageOfficialStatus.official ||
              l.status == LanguageOfficialStatus.deFactoOfficial) {
            return true;
          }
          // Switzerland's 4th national official language (Romansh) is tagged
          // official_regional in CLDR.
          if (iso2 == 'CH' && l.languageCode == 'rm') return true;
          return false;
        })
        .toList(growable: false);

    if (official.isNotEmpty) return official;

    final fallback = languages
        .where((l) => l.languageCode != 'und')
        .take(1)
        .toList(growable: false);
    return fallback;
  }

  factory CountryRecord.fromJson(Map<String, dynamic> json) {
    final rawLangs = json['languages'] as List<dynamic>? ?? const <dynamic>[];
    return CountryRecord(
      iso2: json['iso2'] as String,
      iso3: json['iso3'] as String? ?? '',
      nameRo: json['nameRo'] as String,
      nameEn: json['nameEn'] as String,
      flag: json['flag'] as String? ?? '',
      lon: (json['lon'] as num?)?.toDouble() ?? 0.0,
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      hasPolygon: json['hasPolygon'] as bool? ?? false,
      languages: rawLangs
          .map(
            (e) =>
                CountryLanguageAssociation.fromJson(e as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }
}

class WorldMapPolygon {
  const WorldMapPolygon({required this.iso2, required this.rings});

  final String iso2;

  /// List of polygon rings, each ring is a list of [lon, lat] coordinate pairs.
  final List<List<List<double>>> rings;

  factory WorldMapPolygon.fromJson(Map<String, dynamic> json) {
    final rawRings = json['rings'] as List<dynamic>? ?? const <dynamic>[];
    final rings = rawRings
        .map(
          (ring) => (ring as List<dynamic>)
              .map(
                (pt) => <double>[
                  ((pt as List<dynamic>)[0] as num).toDouble(),
                  (pt[1] as num).toDouble(),
                ],
              )
              .toList(growable: false),
        )
        .toList(growable: false);
    return WorldMapPolygon(iso2: json['iso2'] as String, rings: rings);
  }
}

/// Active selected patient language including optional regional BCP-47 variant.
class SelectedLanguage {
  const SelectedLanguage({
    required this.language,
    required this.bcp47,
    this.variantLabelRo,
  });

  final LanguageRecord language;
  final String bcp47;
  final String? variantLabelRo;

  String get displayLabelRo => variantLabelRo ?? language.nameRo;

  @override
  bool operator ==(Object other) {
    return other is SelectedLanguage &&
        other.language.code == language.code &&
        other.bcp47 == bcp47;
  }

  @override
  int get hashCode => Object.hash(language.code, bcp47);
}
