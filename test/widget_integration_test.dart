import 'dart:async';

import 'package:coser/main.dart';
import 'package:coser/models/conversation_turn.dart';
import 'package:coser/services/country_language_service.dart';
import 'package:coser/services/emergency_phrase_service.dart';
import 'package:coser/services/language_capability_service.dart';
import 'package:coser/state/session_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/mock_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'End-to-end UI flow: 1-tap official language selection, localized patient button, tap-to-start/tap-to-stop recording UI, and language switching',
    (WidgetTester tester) async {
      final clService = AssetCountryLanguageService();
      final capService = DefaultLanguageCapabilityService(clService);
      final mockSpeech = MockSpeechRecognitionService();
      final mockMt = MockTranslationService();
      final mockTts = MockTextToSpeechService();
      final mockAudio = MockAudioSessionService();

      final controller = SessionController(
        countryLanguageService: clService,
        capabilityService: capService,
        speechService: mockSpeech,
        translationService: mockMt,
        ttsService: mockTts,
        audioSessionService: mockAudio,
      );
      final phraseService = EmergencyPhraseService(translationService: mockMt);
      await tester.runAsync(() => controller.initialize());

      await tester.pumpWidget(
        CoserApp(
          sessionController: controller,
          phraseService: phraseService,
          skipSplashDelay: true,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Starts on world map & country selection screen
      expect(find.textContaining('Selectare țară'), findsOneWidget);

      // Search for United Kingdom -> only English official language, no variant chips
      await tester.enterText(find.byType(TextField), 'United Kingdom');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('United Kingdom • GB'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('United Kingdom • GB'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lang_tile_en')), findsOneWidget);
      expect(find.textContaining('en-AU'), findsNothing);
      expect(find.textContaining('en-CA'), findsNothing);

      // Search for Germany -> single official language, 1-tap selection
      await tester.enterText(find.byType(TextField), 'Germania');
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.widgetWithText(ListTile, 'Germania'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.widgetWithText(ListTile, 'Germania'));
      await tester.pumpAndSettle();

      // Patient confirmation prompt is shown right on the single official language card
      expect(find.text('Sprechen Sie Deutsch?'), findsOneWidget);
      final deFinder = find.byKey(const Key('lang_tile_de'));
      await tester.ensureVisible(deFinder);
      await tester.pumpAndSettle();
      await tester.tap(deFinder);
      await tester.pumpAndSettle();

      // 2. Now on ConversationScreen with persistent map header & localized German patient button
      expect(find.byKey(const Key('persistent_map_control')), findsOneWidget);
      expect(find.byKey(const Key('doctor_panel')), findsOneWidget);
      expect(find.byKey(const Key('patient_panel')), findsOneWidget);
      expect(find.text('Zum Sprechen tippen'), findsOneWidget);

      // Verify accessibility: Doctor & Patient microphone buttons have large touch targets (>= 60px)
      final doctorMicSize = tester.getSize(
        find.byKey(const Key('mic_btn_doctor')),
      );
      final patientMicSize = tester.getSize(
        find.byKey(const Key('mic_btn_patient')),
      );
      expect(doctorMicSize.height, greaterThanOrEqualTo(60.0));
      expect(patientMicSize.height, greaterThanOrEqualTo(60.0));

      // 3. Switch language to Spanish -> patient button updates immediately
      final es = clService.findLanguageByCode('es')!;
      await controller.selectPatientLanguage(language: es);
      await tester.pumpAndSettle();
      expect(find.text('Toca para hablar'), findsOneWidget);

      // Switch back to German for explicit tap-to-start / tap-to-stop recording UI test
      final de = clService.findLanguageByCode('de')!;
      await controller.selectPatientLanguage(language: de);
      await tester.pumpAndSettle();
      expect(find.text('Zum Sprechen tippen'), findsOneWidget);

      // 4. Doctor taps to START recording -> unmistakable recording UI appears
      mockSpeech.manualCompleter = Completer<RecognitionResult>();
      mockSpeech.nextTranscript = 'Unde vă doare?';
      await tester.ensureVisible(find.byKey(const Key('mic_btn_doctor')));
      await tester.tap(find.byKey(const Key('mic_btn_doctor')));
      await tester.pump();

      expect(
        find.byKey(const Key('recording_indicator_doctor')),
        findsOneWidget,
      );
      expect(find.text('Oprește'), findsOneWidget);

      // Doctor taps Stop -> processes complete utterance and displays German translation
      await tester.tap(find.byKey(const Key('mic_btn_doctor')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('recording_indicator_doctor')), findsNothing);
      expect(find.text('Wo haben Sie Schmerzen?'), findsOneWidget);

      // 5. Open Emergency Phrases screen and verify instant German sync
      await tester.ensureVisible(
        find.byKey(const Key('emergency_phrases_btn')),
      );
      await tester.tap(find.byKey(const Key('emergency_phrases_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Fraze de urgență'), findsOneWidget);
      expect(find.text('Wo haben Sie Schmerzen?'), findsOneWidget);
      expect(find.text('Traducere revizuită'), findsWidgets);

      // Return to conversation
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 6. Persistent world map is 1-tap accessible during active conversation
      await tester.scrollUntilVisible(
        find.byKey(const Key('persistent_map_control')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('persistent_map_control')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Selectare țară'), findsOneWidget);

      controller.dispose();
    },
  );
}
