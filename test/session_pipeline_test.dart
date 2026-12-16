import 'dart:async';

import 'package:coser/models/conversation_turn.dart';
import 'package:coser/models/emergency_phrase.dart';
import 'package:coser/services/audio_session_service.dart';
import 'package:coser/services/country_language_service.dart';
import 'package:coser/services/emergency_phrase_service.dart';
import 'package:coser/services/language_capability_service.dart';
import 'package:coser/services/speech_recognition_service.dart';
import 'package:coser/services/translation_service.dart';
import 'package:coser/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/mock_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AssetCountryLanguageService clService;
  late DefaultLanguageCapabilityService capService;
  late MockSpeechRecognitionService mockSpeech;
  late MockTranslationService mockMt;
  late MockTextToSpeechService mockTts;
  late MockAudioSessionService mockAudio;
  late SessionController controller;

  setUp(() async {
    clService = AssetCountryLanguageService();
    capService = DefaultLanguageCapabilityService(clService);
    mockSpeech = MockSpeechRecognitionService();
    mockMt = MockTranslationService();
    mockTts = MockTextToSpeechService();
    mockAudio = MockAudioSessionService();

    controller = SessionController(
      countryLanguageService: clService,
      capabilityService: capService,
      speechService: mockSpeech,
      translationService: mockMt,
      ttsService: mockTts,
      audioSessionService: mockAudio,
    );
    await controller.initialize();
  });

  tearDown(() {
    controller.dispose();
  });

  group('Bidirectional Voice Pipeline (RO <-> EN, DE, ES)', () {
    test('Romanian <-> English bidirectional translation, voice selection, and replay', () async {
      final en = clService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(
        language: en,
        bcp47Override: 'en-GB',
        variantLabelRo: 'Engleză (Regatul Unit)',
      );

      // Doctor speaks Romanian
      mockSpeech.nextTranscript = 'Unde vă doare?';
      await controller.startSpeaking(SpeakerRole.doctor);

      expect(mockSpeech.lastRequestedLocale, 'ro-RO');
      expect(
        controller.latestDoctorTurn?.translatedText,
        'Where does it hurt?',
      );
      expect(mockTts.spokenLog.last.locale, 'en-GB');
      expect(mockTts.spokenLog.last.text, 'Where does it hurt?');
      expect(mockAudio.configureLoudspeakerCalls, greaterThanOrEqualTo(1));

      // Patient speaks English
      mockSpeech.nextTranscript = 'I have chest pain.';
      await controller.startSpeaking(SpeakerRole.patient);

      expect(mockSpeech.lastRequestedLocale, 'en-GB');
      expect(
        controller.latestPatientTurn?.translatedText,
        'Am dureri în piept.',
      );
      expect(mockTts.spokenLog.last.locale, 'ro-RO');
      expect(mockTts.spokenLog.last.text, 'Am dureri în piept.');

      // Replay doctor turn
      await controller.replayTurn(controller.latestDoctorTurn!);
      expect(mockTts.spokenLog.last.text, 'Where does it hurt?');
      expect(mockTts.spokenLog.last.locale, 'en-GB');
    });

    test(
      'Romanian <-> German bidirectional translation and regional variant',
      () async {
        final de = clService.findLanguageByCode('de')!;
        await controller.selectPatientLanguage(
          language: de,
          bcp47Override: 'de-AT',
          variantLabelRo: 'Germană (Austria)',
        );

        mockSpeech.nextTranscript = 'Unde vă doare?';
        await controller.startSpeaking(SpeakerRole.doctor);
        expect(
          controller.latestDoctorTurn?.translatedText,
          'Wo haben Sie Schmerzen?',
        );
        expect(mockTts.spokenLog.last.locale, 'de-AT');

        mockSpeech.nextTranscript = 'Ich habe Kopfschmerzen.';
        await controller.startSpeaking(SpeakerRole.patient);
        expect(
          controller.latestPatientTurn?.translatedText,
          'Am dureri de cap.',
        );
        expect(mockTts.spokenLog.last.locale, 'ro-RO');
      },
    );

    test('Romanian <-> Spanish bidirectional translation', () async {
      final es = clService.findLanguageByCode('es')!;
      await controller.selectPatientLanguage(
        language: es,
        bcp47Override: 'es-ES',
      );

      mockSpeech.nextTranscript = 'Unde vă doare?';
      await controller.startSpeaking(SpeakerRole.doctor);
      expect(controller.latestDoctorTurn?.translatedText, '¿Dónde le duele?');
      expect(mockTts.spokenLog.last.locale, 'es-ES');

      mockSpeech.nextTranscript = 'No puedo respirar bien.';
      await controller.startSpeaking(SpeakerRole.patient);
      expect(
        controller.latestPatientTurn?.translatedText,
        'Nu pot respira bine.',
      );
    });

    test('manual language override works independently of country', () async {
      final ch = clService.findCountryByIso2('CH')!;
      controller.selectCountry(ch);
      // Physician manually selects Spanish even if Switzerland was tapped
      final es = clService.findLanguageByCode('es')!;
      await controller.selectPatientLanguage(
        language: es,
        bcp47Override: 'es-MX',
      );
      expect(controller.selectedLanguage?.language.code, 'es');
      expect(controller.selectedLanguage?.bcp47, 'es-MX');
    });

    test(
      'explicit tap-to-start / tap-to-stop stays in recording state until Stop is tapped',
      () async {
        final en = clService.findLanguageByCode('en')!;
        await controller.selectPatientLanguage(language: en);

        final completer = Completer<RecognitionResult>();
        mockSpeech.manualCompleter = completer;
        mockSpeech.nextTranscript = 'Unde vă doare?';

        final turnFuture = controller.startSpeaking(SpeakerRole.doctor);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        // Still actively recording (did NOT auto-stop)
        expect(controller.stage, PipelineStage.listening);
        expect(controller.activeSpeaker, SpeakerRole.doctor);
        expect(controller.isBusy, isTrue);

        // User explicitly taps Stop
        await controller.stopListening();
        await turnFuture;

        expect(mockSpeech.stopCalls, 1);
        expect(controller.stage, PipelineStage.ready);
        expect(controller.isBusy, isFalse);
        expect(
          controller.latestDoctorTurn?.translatedText,
          'Where does it hurt?',
        );
      },
    );
  });

  group('Failure Handling, Safety, Interruptions, and Privacy', () {
    test('microphone permission denial reports clear failure state', () async {
      final en = clService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      mockSpeech.nextError = const SpeechRecognitionException(
        SpeechFailureCode.permissionDenied,
        'Permisiune refuzată',
      );
      await controller.startSpeaking(SpeakerRole.doctor);

      expect(controller.stage, PipelineStage.failed);
      expect(controller.errorMessage, contains('Permisiune refuzată'));
      expect(controller.history, isEmpty);
    });

    test(
      'network loss / provider timeout preserves original transcript',
      () async {
        final en = clService.findLanguageByCode('en')!;
        await controller.selectPatientLanguage(language: en);

        mockSpeech.nextTranscript = 'Aveți alergii la penicilină?';
        mockMt.nextError = const TranslationException(
          TranslationFailureCode.timeout,
          'Conexiunea a expirat.',
        );

        await controller.startSpeaking(SpeakerRole.doctor);

        expect(controller.stage, PipelineStage.failed);
        expect(
          controller.latestDoctorTurn?.originalTranscript,
          'Aveți alergii la penicilină?',
        );
        expect(controller.latestDoctorTurn?.translatedText, isNull);
        expect(controller.latestDoctorTurn?.errorMessage, contains('expirat'));
      },
    );

    test('recording cancellation aborts pipeline cleanly', () async {
      final en = clService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      final completer = Completer<RecognitionResult>();
      mockSpeech.manualCompleter = completer;

      final future = controller.startSpeaking(SpeakerRole.doctor);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, PipelineStage.listening);

      await controller.cancelCurrentOperation();
      await future;

      expect(controller.stage, PipelineStage.cancelled);
      expect(controller.history, isEmpty);
      expect(mockSpeech.cancelCalls, greaterThanOrEqualTo(1));
    });

    test('duplicate taps during active request are ignored safely', () async {
      final en = clService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      final completer = Completer<RecognitionResult>();
      mockSpeech.manualCompleter = completer;

      final first = controller.startSpeaking(SpeakerRole.doctor);
      final second = controller.startSpeaking(SpeakerRole.doctor);
      await Future<void>.delayed(Duration.zero);

      expect(mockSpeech.recognizeCalls, 1);

      completer.complete(
        const RecognitionResult(transcript: 'Unde vă doare?', bcp47: 'ro-RO'),
      );
      await Future.wait(<Future<void>>[first, second]);
      expect(controller.history.length, 1);
    });

    test('mid-session language switch cancels pending request and prevents stale translation', () async {
      final en = clService.findLanguageByCode('en')!;
      final de = clService.findLanguageByCode('de')!;
      await controller.selectPatientLanguage(language: en);

      final mtCompleter = Completer<TranslationResult>();
      mockMt.manualCompleter = mtCompleter;

      final inFlight = controller.startSpeaking(SpeakerRole.doctor);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, PipelineStage.translating);

      // Switch language while translation is still pending
      await controller.selectPatientLanguage(language: de);

      // Stale translation resolves late -> must be discarded!
      mtCompleter.complete(
        const TranslationResult(
          sourceText: 'Unde vă doare?',
          translatedText: 'Where does it hurt?',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'en',
          providerName: 'Mock',
          isOnDevice: true,
        ),
      );
      await inFlight;

      expect(controller.selectedLanguage?.language.code, 'de');
      expect(controller.history, isEmpty);
      expect(mockTts.spokenLog, isEmpty);
    });

    test(
      'audio interruption (incoming call) stops active operation safely',
      () async {
        final en = clService.findLanguageByCode('en')!;
        await controller.selectPatientLanguage(language: en);

        mockSpeech.manualCompleter = Completer<RecognitionResult>();
        final inFlight = controller.startSpeaking(SpeakerRole.doctor);
        expect(controller.stage, PipelineStage.listening);

        mockAudio.emitInterruption(AudioInterruptionReason.incomingCall);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await inFlight;

        expect(controller.isBusy, isFalse);
        expect(controller.statusMessage, contains('apel telefonic'));
      },
    );

    test(
      'session clearing removes all in-memory transcripts and resets state',
      () async {
        final en = clService.findLanguageByCode('en')!;
        await controller.selectPatientLanguage(language: en);

        mockSpeech.nextTranscript = 'Unde vă doare?';
        await controller.startSpeaking(SpeakerRole.doctor);
        expect(controller.history.length, 1);

        await controller.endAndClearSession();
        expect(controller.history, isEmpty);
        expect(controller.latestDoctorTurn, isNull);
        expect(controller.stage, PipelineStage.ready);
      },
    );

    test('unsupported language blocks translation rather than substituting English', () async {
      final rm = clService.findLanguageByCode('rm')!;
      await controller.selectPatientLanguage(language: rm);

      await controller.startSpeaking(SpeakerRole.doctor);
      expect(controller.stage, PipelineStage.unsupported);
      expect(mockMt.translateCalls, 0);
    });
  });

  group('Emergency Phrase Library', () {
    test('covers all 11 clinical categories and distinguishes reviewed vs auto-translated', () async {
      final phraseService = EmergencyPhraseService(translationService: mockMt);

      for (final category in PhraseCategory.values) {
        expect(
          phraseService.phrasesByCategory(category),
          isNotEmpty,
          reason: 'Category $category must contain clinical phrases',
        );
      }

      final painPhrase = phraseService
          .phrasesByCategory(PhraseCategory.painAndLocation)
          .first;

      // Reviewed language (DE)
      final deResolved = await phraseService.resolvePhrase(painPhrase, 'de');
      expect(deResolved.reviewStatus, TranslationReviewStatus.reviewed);
      expect(deResolved.translatedText, 'Wo haben Sie Schmerzen?');

      // Auto-translated fallback language (PT)
      final ptResolved = await phraseService.resolvePhrase(painPhrase, 'pt');
      expect(ptResolved.reviewStatus, TranslationReviewStatus.autoTranslated);
      expect(ptResolved.translatedText, 'Onde dói?');
    });
  });
}
