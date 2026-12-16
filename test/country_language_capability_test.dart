import 'package:coser/models/language_capability.dart';
import 'package:coser/services/country_language_service.dart';
import 'package:coser/services/language_capability_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AssetCountryLanguageService clService;
  late DefaultLanguageCapabilityService capService;

  setUpAll(() async {
    clService = AssetCountryLanguageService();
    await clService.initialize();
    capService = DefaultLanguageCapabilityService(clService);
  });

  group('Worldwide Country & CLDR Language Dataset', () {
    test(
      'loads complete ISO 3166-1 territories and Natural Earth vector polygons',
      () {
        expect(clService.allCountries.length, greaterThanOrEqualTo(240));
        expect(clService.mapPolygons.length, greaterThanOrEqualTo(170));
        expect(clService.allLanguages.length, greaterThanOrEqualTo(200));

        // Verify microstates and island territories are represented
        expect(clService.findCountryByIso2('AD'), isNotNull); // Andorra
        expect(clService.findCountryByIso2('MT'), isNotNull); // Malta
        expect(clService.findCountryByIso2('SG'), isNotNull); // Singapore
        expect(clService.findCountryByIso2('MV'), isNotNull); // Maldives
        expect(clService.findCountryByIso2('VA'), isNotNull); // Vatican
      },
    );

    test('country search matches Romanian, English, ISO-2, and diacritic-free queries', () {
      final switzerland = clService.searchCountries('Elvetia');
      expect(switzerland.any((c) => c.iso2 == 'CH'), isTrue);

      final spain = clService.searchCountries('Spain');
      expect(spain.any((c) => c.iso2 == 'ES'), isTrue);

      final germanyByIso = clService.searchCountries('DE');
      expect(germanyByIso.any((c) => c.iso2 == 'DE'), isTrue);
    });

    test(
      'multi-language countries expose all official and regional languages',
      () {
        // Switzerland must expose German, French, Italian, and Romansh
        final ch = clService.findCountryByIso2('CH')!;
        final chLangCodes = ch.languages.map((l) => l.languageCode).toSet();
        expect(chLangCodes, containsAll(<String>['de', 'fr', 'it', 'rm']));

        // Spain must expose Spanish, Catalan, Basque, and Galician
        final es = clService.findCountryByIso2('ES')!;
        final esLangCodes = es.languages.map((l) => l.languageCode).toSet();
        expect(esLangCodes, containsAll(<String>['es', 'ca', 'eu', 'gl']));
      },
    );

    test('independent language search works across Romanian, English, and autonyms', () {
      expect(
        clService.searchLanguages('Catal').any((l) => l.code == 'ca'),
        isTrue,
      );
      expect(
        clService.searchLanguages('Deutsch').any((l) => l.code == 'de'),
        isTrue,
      );
      expect(
        clService.searchLanguages('العربية').any((l) => l.code == 'ar'),
        isTrue,
      );
    });

    test(
      'regional language variants are preserved for pluricentric languages',
      () {
        final de = clService.findLanguageByCode('de')!;
        final deVariants = de.variants.map((v) => v.bcp47).toSet();
        expect(deVariants, containsAll(<String>['de-DE', 'de-AT', 'de-CH']));

        final es = clService.findLanguageByCode('es')!;
        final esVariants = es.variants.map((v) => v.bcp47).toSet();
        expect(esVariants, containsAll(<String>['es-ES', 'es-MX']));

        final en = clService.findLanguageByCode('en')!;
        final enVariants = en.variants.map((v) => v.bcp47).toSet();
        expect(enVariants, containsAll(<String>['en-US', 'en-GB']));
      },
    );
  });

  group('Language Capability Registry', () {
    test(
      'detects full speech-to-speech for initial validation pairs (EN, DE, ES)',
      () {
        for (final code in const <String>['en', 'de', 'es']) {
          final lang = clService.findLanguageByCode(code)!;
          final cap = capService.assessLanguage(lang);
          expect(cap.translationAvailable, isTrue);
          expect(cap.asrAvailable, isTrue);
          expect(cap.ttsAvailable, isTrue);
          expect(cap.pipelineStatus, PipelineSupportStatus.fullSpeechToSpeech);
        }
      },
    );

    test(
      'detects unsupported language accurately without substituting English',
      () {
        // Romansh (rm) is not in ML Kit on-device MT when cloud is unconfigured
        final rm = clService.findLanguageByCode('rm')!;
        final cap = capService.assessLanguage(
          rm,
          cloudTranslationConfigured: false,
        );
        expect(cap.translationAvailable, isFalse);
        expect(cap.pipelineStatus, PipelineSupportStatus.unsupported);
        expect(cap.knownLimitations, isNotEmpty);
      },
    );

    test(
      'detects partial text-only capability when device lacks ASR/TTS locale',
      () {
        final en = clService.findLanguageByCode('en')!;
        final cap = capService.assessLanguage(
          en,
          deviceAsrLocales: const <String>{'ro-RO'},
          deviceTtsLocales: const <String>{'ro-RO'},
        );
        expect(cap.translationAvailable, isTrue);
        expect(cap.asrAvailable, isFalse);
        expect(cap.ttsAvailable, isFalse);
        expect(cap.pipelineStatus, PipelineSupportStatus.partialTextOrOneWay);
      },
    );
  });
}
