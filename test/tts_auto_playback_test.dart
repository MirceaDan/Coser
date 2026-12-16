import 'dart:async';

import 'package:coser/models/conversation_turn.dart';
import 'package:coser/services/country_language_service.dart';
import 'package:coser/services/language_capability_service.dart';
import 'package:coser/services/text_to_speech_service.dart';
import 'package:coser/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/mock_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AssetCountryLanguageService countryService;
  late DefaultLanguageCapabilityService capabilityService;
  late MockSpeechRecognitionService speechService;
  late MockTranslationService translationService;
  late MockTextToSpeechService ttsService;
  late MockAudioSessionService audioService;
  late SessionController controller;

  setUp(() async {
    countryService = AssetCountryLanguageService();
    capabilityService = DefaultLanguageCapabilityService(countryService);
    speechService = MockSpeechRecognitionService();
    translationService = MockTranslationService();
    ttsService = MockTextToSpeechService();
    audioService = MockAudioSessionService();

    controller = SessionController(
      countryLanguageService: countryService,
      capabilityService: capabilityService,
      speechService: speechService,
      translationService: translationService,
      ttsService: ttsService,
      audioSessionService: audioService,
    );
    await controller.initialize();
  });

  tearDown(() {
    controller.dispose();
  });

  test(
    'Patient-to-doctor translation automatically speaks Romanian (ro-RO) and returns to Ready',
    () async {
      final en = countryService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      speechService.nextTranscript = 'My chest hurts since this morning.';

      await controller.startSpeaking(SpeakerRole.patient);

      expect(controller.stage, PipelineStage.ready);
      expect(controller.history.length, 1);
      final turn = controller.history.single;
      expect(turn.speaker, SpeakerRole.patient);
      expect(turn.sourceLanguageCode, 'en');
      expect(turn.targetLanguageCode, 'ro');
      expect(turn.targetBcp47, 'ro-RO');
      expect(turn.translatedText, '[ro] My chest hurts since this morning.');
      expect(turn.ttsPlayed, isTrue);

      expect(ttsService.spokenLog.length, 1);
      expect(
        ttsService.spokenLog.single.text,
        '[ro] My chest hurts since this morning.',
      );
      expect(ttsService.spokenLog.single.locale, 'ro-RO');
      expect(audioService.configureLoudspeakerCalls, 1);
      expect(audioService.releaseCalls, greaterThanOrEqualTo(1));
    },
  );

  test(
    'Doctor-to-patient translation automatically speaks in selected patient language even when startup TTS locale list was empty',
    () async {
      // Simulate startup where Android TTS had not finished enumerating locales yet.
      final emptyStartupTts = MockTextToSpeechService(
        availableLocales: const <String>{},
      );
      final ctrl = SessionController(
        countryLanguageService: countryService,
        capabilityService: capabilityService,
        speechService: speechService,
        translationService: translationService,
        ttsService: emptyStartupTts,
        audioSessionService: audioService,
      );
      addTearDown(ctrl.dispose);
      await ctrl.initialize();

      final de = countryService.findLanguageByCode('de')!;
      await ctrl.selectPatientLanguage(language: de);

      speechService.nextTranscript = 'Unde vă doare?';

      await ctrl.startSpeaking(SpeakerRole.doctor);

      expect(ctrl.stage, PipelineStage.ready);
      expect(emptyStartupTts.spokenLog.length, 1);
      expect(emptyStartupTts.spokenLog.single.text, 'Wo haben Sie Schmerzen?');
      expect(emptyStartupTts.spokenLog.single.locale, 'de-DE');
      expect(ctrl.history.single.ttsPlayed, isTrue);
    },
  );

  test(
    'Independent TTS locale resolution picks installed German voice (de-DE) for Austria (de-AT) without substituting another language',
    () async {
      final ttsOnlyDeDe = MockTextToSpeechService(
        availableLocales: const <String>{'ro-RO', 'de-DE', 'en-US'},
      );
      final ctrl = SessionController(
        countryLanguageService: countryService,
        capabilityService: capabilityService,
        speechService: speechService,
        translationService: translationService,
        ttsService: ttsOnlyDeDe,
        audioSessionService: audioService,
      );
      addTearDown(ctrl.dispose);
      await ctrl.initialize();

      final austria = countryService.findCountryByIso2('AT')!;
      final de = countryService.findLanguageByCode('de')!;
      await ctrl.selectPatientLanguage(
        language: de,
        associatedCountry: austria,
      );

      speechService.nextTranscript = 'Unde vă doare?';

      await ctrl.startSpeaking(SpeakerRole.doctor);

      expect(ttsOnlyDeDe.spokenLog.length, 1);
      expect(ttsOnlyDeDe.spokenLog.single.locale, 'de-DE');
      expect(ctrl.history.single.targetBcp47, 'de-DE');

      // Verify same-language candidate helper never injects English for ro-RO or de-AT.
      final roCandidates = DeviceTextToSpeechService.buildSameLanguageCandidates(
        'ro-RO',
      );
      expect(roCandidates, containsAllInOrder(<String>['ro-RO', 'ro']));
      expect(roCandidates.any((c) => c.startsWith('en')), isFalse);

      final deAtCandidates =
          DeviceTextToSpeechService.buildSameLanguageCandidates('de-AT');
      expect(
        deAtCandidates,
        containsAllInOrder(<String>['de-AT', 'de-DE', 'de']),
      );
      expect(deAtCandidates.any((c) => c.startsWith('en')), isFalse);
    },
  );

  test(
    'Missing Romanian voice keeps translated text visible, exposes install action, avoids repeating banner, and recovers to Ready',
    () async {
      final en = countryService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      ttsService.nextError = const TextToSpeechException(
        'Nu există voce TTS instalată pentru limba ro-RO.',
        code: TtsFailureCode.missingVoiceData,
        requestedLocale: 'ro-RO',
        canInstallVoiceData: true,
        recommendedEngine: 'com.google.android.tts',
      );

      speechService.nextTranscript = 'My chest hurts since this morning.';

      // First turn: banner is shown with install action, translated text kept.
      await controller.startSpeaking(SpeakerRole.patient);
      expect(controller.stage, PipelineStage.ready);
      expect(controller.history.length, 1);
      expect(
        controller.history.single.translatedText,
        '[ro] My chest hurts since this morning.',
      );
      expect(controller.history.single.ttsPlayed, isFalse);
      expect(controller.errorMessage, contains('ro-RO'));
      expect(controller.hasMissingVoiceAction, isTrue);

      // Second turn with same missing voice: do not re-spam error banner.
      await controller.startSpeaking(SpeakerRole.patient);
      expect(controller.stage, PipelineStage.ready);
      expect(controller.history.length, 2);
      expect(controller.errorMessage, isNull);
      expect(controller.hasMissingVoiceAction, isTrue);

      // Invoking install action forwards recommended engine and resets notice.
      final opened = await controller.openTtsVoiceInstall();
      expect(opened, isTrue);
      expect(ttsService.openInstallCalls, 1);
      expect(ttsService.lastInstallEngine, 'com.google.android.tts');
      expect(controller.hasMissingVoiceAction, isFalse);
    },
  );

  test(
    'TTS initialization and playback failures preserve translated text and recover to Ready',
    () async {
      final es = countryService.findLanguageByCode('es')!;
      await controller.selectPatientLanguage(language: es);

      ttsService.nextError = const TextToSpeechException(
        'Motorul de sinteză vocală (TTS) nu a putut fi inițializat.',
        code: TtsFailureCode.initializationFailed,
      );

      speechService.nextTranscript = 'Unde vă doare?';

      await controller.startSpeaking(SpeakerRole.doctor);

      expect(controller.stage, PipelineStage.ready);
      expect(controller.history.single.translatedText, '¿Dónde le duele?');
      expect(controller.history.single.ttsPlayed, isFalse);
      expect(controller.errorMessage, contains('inițializat'));

      // Subsequent turn succeeds once TTS recovers.
      ttsService.nextError = null;
      await controller.startSpeaking(SpeakerRole.doctor);
      expect(controller.stage, PipelineStage.ready);
      expect(controller.history.last.ttsPlayed, isTrue);
      expect(controller.errorMessage, isNull);
    },
  );

  test(
    'Recording while TTS is active immediately interrupts playback and starts listening',
    () async {
      final en = countryService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      final speakGate = Completer<void>();
      ttsService.manualSpeakCompleter = speakGate;

      speechService.nextTranscript = 'Unde vă doare?';

      // Start doctor turn; it will pause inside TTS playback.
      final firstTurnFuture = controller.startSpeaking(SpeakerRole.doctor);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, PipelineStage.playingAudio);

      // Now patient taps Speak while TTS is still playing!
      ttsService.manualSpeakCompleter = null;
      final listenGate = Completer<RecognitionResult>();
      speechService.manualCompleter = listenGate;

      final secondTurnFuture = controller.startSpeaking(SpeakerRole.patient);
      await Future<void>.delayed(Duration.zero);

      expect(ttsService.stopCalls, greaterThanOrEqualTo(1));
      expect(controller.stage, PipelineStage.listening);
      expect(controller.activeSpeaker, SpeakerRole.patient);

      // Finish patient utterance and ensure it translates and speaks cleanly.
      listenGate.complete(
        const RecognitionResult(
          transcript: 'My chest hurts since this morning.',
          bcp47: 'en-US',
          confidence: 0.95,
        ),
      );
      await firstTurnFuture;
      await secondTurnFuture;

      expect(controller.stage, PipelineStage.ready);
      expect(ttsService.spokenLog.last.locale, 'ro-RO');
    },
  );

  test(
    'Replay does not cause simultaneous duplicate speech and is ignored while recording',
    () async {
      final en = countryService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      speechService.nextTranscript = 'Unde vă doare?';
      await controller.startSpeaking(SpeakerRole.doctor);
      final turn = controller.history.single;
      expect(ttsService.spokenLog.length, 1);

      // Replay while already playing stops prior playback cleanly first.
      final firstReplayGate = Completer<void>();
      ttsService.manualSpeakCompleter = firstReplayGate;
      final r1 = controller.replayTurn(turn);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, PipelineStage.playingAudio);

      ttsService.manualSpeakCompleter = null;
      final r2 = controller.replayTurn(turn);
      await Future.wait(<Future<void>>[r1, r2]);
      expect(ttsService.stopCalls, greaterThanOrEqualTo(1));
      expect(controller.stage, PipelineStage.ready);

      // Replay while recording is ignored and does not stop recording.
      final listenGate = Completer<RecognitionResult>();
      speechService.manualCompleter = listenGate;
      final recFuture = controller.startSpeaking(SpeakerRole.patient);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, PipelineStage.listening);

      final countBefore = ttsService.spokenLog.length;
      await controller.replayTurn(turn);
      expect(ttsService.spokenLog.length, countBefore);
      expect(controller.stage, PipelineStage.listening);

      await controller.cancelCurrentOperation();
      await recFuture;
    },
  );

  test(
    'Cancellation and session termination during translation prevent stale translations from being spoken',
    () async {
      final en = countryService.findLanguageByCode('en')!;
      await controller.selectPatientLanguage(language: en);

      final mtGate = Completer<TranslationResult>();
      translationService.manualCompleter = mtGate;

      speechService.nextTranscript = 'Unde vă doare?';

      final turnFuture = controller.startSpeaking(SpeakerRole.doctor);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, PipelineStage.translating);

      // End and clear session before translation completes.
      await controller.endAndClearSession();
      expect(controller.stage, PipelineStage.ready);
      expect(controller.history, isEmpty);

      // Late translation result arrives after session termination.
      mtGate.complete(
        const TranslationResult(
          sourceText: 'Unde vă doare?',
          translatedText: 'Where does it hurt?',
          sourceLanguageCode: 'ro',
          targetLanguageCode: 'en',
          providerName: 'Mock',
          isOnDevice: true,
        ),
      );
      await turnFuture;

      // Must NOT speak stale translation or add it to cleared history!
      expect(ttsService.spokenLog, isEmpty);
      expect(controller.history, isEmpty);
      expect(controller.stage, PipelineStage.ready);
    },
  );
}
