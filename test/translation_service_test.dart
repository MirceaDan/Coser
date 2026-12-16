import 'package:coser/models/conversation_turn.dart';
import 'package:coser/services/country_language_service.dart';
import 'package:coser/services/language_capability_service.dart';
import 'package:coser/services/translation_service.dart';
import 'package:coser/state/session_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'fakes/mock_services.dart';

class _FakeMlKitBackend implements MlKitTranslatorBackend {
  final Set<String> downloadedModels = <String>{};
  final List<String> checkedModels = <String>[];
  final List<String> downloadAttempts = <String>[];
  final List<String> closedPairs = <String>[];
  final List<String> translatedPairs = <String>[];

  Object? checkError;
  Object? downloadError;
  bool downloadReturnValue = true;
  Duration downloadDelay = Duration.zero;
  Object? translateError;
  bool disposed = false;

  @override
  Future<bool> isModelDownloaded(String bcpCode) async {
    checkedModels.add(bcpCode);
    if (checkError != null) throw checkError!;
    return downloadedModels.contains(bcpCode);
  }

  @override
  Future<bool> downloadModel(
    String bcpCode, {
    bool isWifiRequired = false,
  }) async {
    downloadAttempts.add(bcpCode);
    if (downloadDelay > Duration.zero) {
      await Future<void>.delayed(downloadDelay);
    }
    if (downloadError != null) throw downloadError!;
    if (downloadReturnValue) {
      downloadedModels.add(bcpCode);
    }
    return downloadReturnValue;
  }

  @override
  Future<String> translateText({
    required TranslateLanguage source,
    required TranslateLanguage target,
    required String text,
  }) async {
    final pair = '${source.bcpCode}->${target.bcpCode}';
    translatedPairs.add(pair);
    if (translateError != null) throw translateError!;
    return '[$pair] $text';
  }

  @override
  Future<void> closeTranslator({
    required TranslateLanguage source,
    required TranslateLanguage target,
  }) async {
    closedPairs.add('${source.bcpCode}->${target.bcpCode}');
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MlKitTranslationService — normalization, models, errors & recovery', () {
    test('normalizes regional locales (en-US, de-AT, es-ES, nb-NO, zh-CN)', () {
      expect(normalizeTranslationLanguageCode('en-US'), 'en');
      expect(normalizeTranslationLanguageCode('de-AT'), 'de');
      expect(normalizeTranslationLanguageCode('es_ES'), 'es');
      expect(normalizeTranslationLanguageCode('nb-NO'), 'no');
      expect(normalizeTranslationLanguageCode('zh-Hans-CN'), 'zh');
      expect(normalizeTranslationLanguageCode('iw'), 'he');
      expect(normalizeTranslationLanguageCode('fil-PH'), 'tl');

      final service = MlKitTranslationService(backend: _FakeMlKitBackend());
      expect(service.supportsLanguagePair('ro', 'en-US'), isTrue);
      expect(service.supportsLanguagePair('en-US', 'ro-RO'), isTrue);
      expect(service.supportsLanguagePair('ro', 'de-AT'), isTrue);
      expect(service.supportsLanguagePair('de-AT', 'ro'), isTrue);
      expect(service.supportsLanguagePair('ro', 'es-ES'), isTrue);
      expect(service.supportsLanguagePair('es-MX', 'ro'), isTrue);
      expect(service.supportsLanguagePair('ro', 'zu'), isFalse);
      expect(service.supportsLanguagePair('am', 'ro'), isFalse);
    });

    test(
      'downloads missing non-English models once and skips download for built-in English pivot',
      () async {
        final backend = _FakeMlKitBackend();
        final service = MlKitTranslationService(backend: backend);
        final downloading = <String>[];

        final roToEn = await service.translate(
          text: 'Unde vă doare?',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'en-US',
          onDownloadingModel: downloading.add,
        );
        expect(roToEn.translatedText, '[ro->en] Unde vă doare?');
        expect(roToEn.sourceLanguageCode, 'ro');
        expect(roToEn.targetLanguageCode, 'en');
        expect(backend.downloadAttempts, <String>['ro']);
        expect(downloading, <String>['ro']);

        // Reverse direction uses already-downloaded ro model without re-downloading.
        final enToRo = await service.translate(
          text: 'My chest hurts.',
          sourceLanguageCode: 'en-US',
          targetLanguageCode: 'ro',
        );
        expect(enToRo.translatedText, '[en->ro] My chest hurts.');
        expect(backend.downloadAttempts, <String>['ro']);

        // German (de-AT) downloads only 'de' since 'ro' is already present.
        final roToDe = await service.translate(
          text: 'Respirați adânc.',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'de-AT',
        );
        expect(roToDe.translatedText, '[ro->de] Respirați adânc.');
        expect(backend.downloadAttempts, <String>['ro', 'de']);

        // Spanish (es-ES) downloads only 'es'.
        final esToRo = await service.translate(
          text: 'Me duele el pecho.',
          sourceLanguageCode: 'es-ES',
          targetLanguageCode: 'ro',
        );
        expect(esToRo.translatedText, '[es->ro] Me duele el pecho.');
        expect(backend.downloadAttempts, <String>['ro', 'de', 'es']);
      },
    );

    test('deduplicates concurrent downloads for the same language model', () async {
      final backend = _FakeMlKitBackend()
        ..downloadDelay = const Duration(milliseconds: 40);
      final service = MlKitTranslationService(backend: backend);

      await Future.wait(<Future<void>>[
        service.ensureModelsReady(
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'de-AT',
        ),
        service.ensureModelsReady(
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'de',
        ),
      ]);

      expect(
        backend.downloadAttempts.where((c) => c == 'ro').length,
        1,
      );
      expect(
        backend.downloadAttempts.where((c) => c == 'de').length,
        1,
      );
    });

    test('reports unsupported language pair cleanly without substituting text', () async {
      final backend = _FakeMlKitBackend();
      final service = MlKitTranslationService(backend: backend);

      await expectLater(
        service.translate(
          text: 'Bună ziua',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'zu',
        ),
        throwsA(
          isA<TranslationException>().having(
            (e) => e.code,
            'code',
            TranslationFailureCode.unsupportedLanguage,
          ),
        ),
      );
      expect(backend.translatedPairs, isEmpty);
    });

    test('separates initialization failure, model download failure, and network error', () async {
      final initBackend = _FakeMlKitBackend()
        ..checkError = PlatformException(
          code: 'error',
          message: 'No RemoteModelManager registered',
        );
      final initService = MlKitTranslationService(backend: initBackend);
      await expectLater(
        initService.translate(
          text: 'Test',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'en',
        ),
        throwsA(
          isA<TranslationException>()
              .having((e) => e.code, 'code', TranslationFailureCode.initializationFailed)
              .having((e) => e.diagnosticDetail, 'diagnosticDetail', contains('PlatformException')),
        ),
      );

      final netBackend = _FakeMlKitBackend()
        ..downloadError = PlatformException(
          code: 'error',
          message: 'Unable to resolve host: network unavailable',
        );
      final netService = MlKitTranslationService(backend: netBackend);
      await expectLater(
        netService.translate(
          text: 'Test',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'de',
        ),
        throwsA(
          isA<TranslationException>().having(
            (e) => e.code,
            'code',
            TranslationFailureCode.networkError,
          ),
        ),
      );

      final dlBackend = _FakeMlKitBackend()
        ..downloadError = PlatformException(
          code: 'error',
          message: 'Insufficient storage space',
        );
      final dlService = MlKitTranslationService(backend: dlBackend);
      await expectLater(
        dlService.translate(
          text: 'Test',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'es',
        ),
        throwsA(
          isA<TranslationException>().having(
            (e) => e.code,
            'code',
            TranslationFailureCode.modelDownloadFailed,
          ),
        ),
      );
    });

    test('evicts broken translator on provider error and recovers on retry', () async {
      final backend = _FakeMlKitBackend()
        ..downloadedModels.addAll(<String>{'ro', 'de'})
        ..translateError = PlatformException(
          code: 'error translating',
          message: 'Transient native error',
        );
      final service = MlKitTranslationService(backend: backend);

      await expectLater(
        service.translate(
          text: 'Unde vă doare?',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'de',
        ),
        throwsA(
          isA<TranslationException>().having(
            (e) => e.code,
            'code',
            TranslationFailureCode.providerError,
          ),
        ),
      );
      expect(backend.closedPairs, <String>['ro->de']);

      // Clear transient error and verify clean recovery.
      backend.translateError = null;
      final recovered = await service.translate(
        text: 'Unde vă doare?',
        sourceLanguageCode: 'ro',
        targetLanguageCode: 'de',
      );
      expect(recovered.translatedText, '[ro->de] Unde vă doare?');

      await service.dispose();
      expect(backend.disposed, isTrue);
      await expectLater(
        service.translate(
          text: 'Test',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'de',
        ),
        throwsA(
          isA<TranslationException>().having(
            (e) => e.code,
            'code',
            TranslationFailureCode.initializationFailed,
          ),
        ),
      );
    });
  });

  group('SessionController — translation pipeline, TTS handoff & error recovery', () {
    late AssetCountryLanguageService clService;
    late DefaultLanguageCapabilityService capService;

    setUpAll(() async {
      clService = AssetCountryLanguageService();
      await clService.initialize();
      capService = DefaultLanguageCapabilityService(clService);
    });

    test(
      'verifies ro↔en-US, ro↔de-AT, ro↔es-ES directions, TTS receives translated text, and recovers from download failure',
      () async {
        final backend = _FakeMlKitBackend();
        final translationService = CompositeTranslationService(
          onDevice: MlKitTranslationService(backend: backend),
        );
        final speech = MockSpeechRecognitionService();
        final tts = MockTextToSpeechService();
        final audio = MockAudioSessionService();

        final controller = SessionController(
          countryLanguageService: clService,
          capabilityService: capService,
          speechService: speech,
          translationService: translationService,
          ttsService: tts,
          audioSessionService: audio,
        );
        await controller.initialize();

        // 1. Romanian ↔ English (en-US)
        final en = clService.findLanguageByCode('en')!;
        await controller.selectPatientLanguage(
          language: en,
          bcp47Override: 'en-US',
        );
        speech.nextTranscript = 'Unde vă doare?';
        await controller.startSpeaking(SpeakerRole.doctor);

        expect(controller.stage, PipelineStage.ready);
        expect(controller.latestDoctorTurn?.sourceLanguageCode, 'ro');
        expect(controller.latestDoctorTurn?.targetLanguageCode, 'en');
        expect(
          controller.latestDoctorTurn?.translatedText,
          '[ro->en] Unde vă doare?',
        );
        // TTS must receive translated text (not original transcript) in target locale.
        expect(tts.spokenLog.last.text, '[ro->en] Unde vă doare?');
        expect(tts.spokenLog.last.locale, 'en-US');

        // Patient English → Romanian
        speech.nextTranscript = 'I have chest pain.';
        await controller.startSpeaking(SpeakerRole.patient);
        expect(controller.latestPatientTurn?.sourceLanguageCode, 'en');
        expect(controller.latestPatientTurn?.targetLanguageCode, 'ro');
        expect(tts.spokenLog.last.text, '[en->ro] I have chest pain.');
        expect(tts.spokenLog.last.locale, 'ro-RO');

        // 2. Romanian ↔ German (de-AT): simulate model download failure first, then recover
        backend.downloadError = PlatformException(
          code: 'error',
          message: 'network unavailable',
        );
        final de = clService.findLanguageByCode('de')!;
        await controller.selectPatientLanguage(
          language: de,
          bcp47Override: 'de-AT',
        );
        speech.nextTranscript = 'Aveți alergii?';
        await controller.startSpeaking(SpeakerRole.doctor);

        expect(controller.stage, PipelineStage.failed);
        expect(controller.isBusy, isFalse);
        expect(controller.errorMessage, contains('conexiune la internet'));
        // Transcript preserved; no fabricated translation; TTS not called for failed turn.
        expect(controller.latestDoctorTurn?.originalTranscript, 'Aveți alergii?');
        expect(controller.latestDoctorTurn?.translatedText, isNull);

        // Recover cleanly when network returns
        backend.downloadError = null;
        speech.nextTranscript = 'Aveți alergii?';
        await controller.startSpeaking(SpeakerRole.doctor);
        expect(controller.stage, PipelineStage.ready);
        expect(
          controller.latestDoctorTurn?.translatedText,
          '[ro->de] Aveți alergii?',
        );
        expect(tts.spokenLog.last.text, '[ro->de] Aveți alergii?');
        expect(tts.spokenLog.last.locale, 'de-AT');

        // Patient German → Romanian
        speech.nextTranscript = 'Ich habe Schmerzen.';
        await controller.startSpeaking(SpeakerRole.patient);
        expect(tts.spokenLog.last.text, '[de->ro] Ich habe Schmerzen.');
        expect(tts.spokenLog.last.locale, 'ro-RO');

        // 3. Romanian ↔ Spanish (es-ES)
        final es = clService.findLanguageByCode('es')!;
        await controller.selectPatientLanguage(
          language: es,
          bcp47Override: 'es-ES',
        );
        speech.nextTranscript = 'Respirați adânc.';
        await controller.startSpeaking(SpeakerRole.doctor);
        expect(tts.spokenLog.last.text, '[ro->es] Respirați adânc.');
        expect(tts.spokenLog.last.locale, 'es-ES');

        controller.dispose();
        await translationService.dispose();
      },
    );
  });
}
