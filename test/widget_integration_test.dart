import 'package:coser/main.dart';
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
    'End-to-end UI flow: country selection, confirmation, conversation, persistent map, emergency phrases, and large touch targets',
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

      // Search for Germany
      await tester.enterText(find.byType(TextField), 'Germania');
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.widgetWithText(ListTile, 'Germania'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.widgetWithText(ListTile, 'Germania'));
      await tester.pumpAndSettle();

      // Scroll to German language tile and select it
      final deFinder = find.textContaining('Germană • Deutsch').first;
      await tester.ensureVisible(deFinder);
      await tester.pumpAndSettle();
      await tester.tap(deFinder);
      await tester.pumpAndSettle();

      // Patient confirmation dialog appears with German prompt
      expect(find.text('Sprechen Sie Deutsch?'), findsOneWidget);
      await tester.tap(find.text('Confirmă limba'));
      await tester.pumpAndSettle();

      // 2. Now on ConversationScreen with persistent map header
      expect(find.byKey(const Key('persistent_map_control')), findsOneWidget);
      expect(find.byKey(const Key('doctor_panel')), findsOneWidget);
      expect(find.byKey(const Key('patient_panel')), findsOneWidget);

      // Verify accessibility: Doctor & Patient microphone buttons have large touch targets (>= 60px)
      final doctorMicSize = tester.getSize(
        find.byKey(const Key('mic_btn_doctor')),
      );
      final patientMicSize = tester.getSize(
        find.byKey(const Key('mic_btn_patient')),
      );
      expect(doctorMicSize.height, greaterThanOrEqualTo(60.0));
      expect(patientMicSize.height, greaterThanOrEqualTo(60.0));

      // 3. Doctor speaks Romanian -> German translation displayed
      mockSpeech.nextTranscript = 'Unde vă doare?';
      await tester.ensureVisible(find.byKey(const Key('mic_btn_doctor')));
      await tester.tap(find.byKey(const Key('mic_btn_doctor')));
      await tester.pumpAndSettle();

      expect(find.text('Wo haben Sie Schmerzen?'), findsOneWidget);

      // 4. Open Emergency Phrases screen and verify instant German sync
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

      // 5. Persistent world map is 1-tap accessible during active conversation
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
