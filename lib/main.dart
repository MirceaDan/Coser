import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'screens/conversation_screen.dart';
import 'screens/country_language_screen.dart';
import 'services/audio_session_service.dart';
import 'services/country_language_service.dart';
import 'services/emergency_phrase_service.dart';
import 'services/generative_tts_service.dart';
import 'services/language_capability_service.dart';
import 'services/speech_recognition_service.dart';
import 'services/text_to_speech_service.dart';
import 'services/translation_service.dart';
import 'state/session_controller.dart';
import 'theme/coser_theme.dart';

/// Optional cloud translation backend proxy configured at build time via
/// `--dart-define=COSER_TRANSLATE_ENDPOINT=https://...` (never hardcoded secrets).
const String _kCloudTranslateEndpoint = String.fromEnvironment(
  'COSER_TRANSLATE_ENDPOINT',
);
const String _kCloudTranslateToken = String.fromEnvironment(
  'COSER_TRANSLATE_TOKEN',
);

/// Optional EU generative TTS backend proxy (Gemini 3.8 Flash / Flash-Lite TTS)
/// configured at build time via `--dart-define=COSER_TTS_ENDPOINT=https://...`.
/// Provider API keys and GCP credentials are NEVER embedded in the Android APK.
const String _kCloudTtsEndpoint = String.fromEnvironment('COSER_TTS_ENDPOINT');
const String _kCloudTtsToken = String.fromEnvironment('COSER_TTS_TOKEN');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CoserApp());
}

class CoserApp extends StatefulWidget {
  const CoserApp({
    super.key,
    this.sessionController,
    this.phraseService,
    this.skipSplashDelay = false,
  });

  final SessionController? sessionController;
  final EmergencyPhraseService? phraseService;
  final bool skipSplashDelay;

  @override
  State<CoserApp> createState() => _CoserAppState();
}

class _CoserAppState extends State<CoserApp> with WidgetsBindingObserver {
  late final SessionController _controller;
  late final EmergencyPhraseService _phraseService;
  late final bool _ownsController;
  bool _ready = false;
  bool _enteredConversation = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (widget.sessionController != null) {
      _controller = widget.sessionController!;
      _ownsController = false;
    } else {
      final clService = AssetCountryLanguageService();
      final capabilityService = DefaultLanguageCapabilityService(clService);
      final cloudService = _kCloudTranslateEndpoint.isNotEmpty
          ? CloudTranslationService(
              endpointUrl: _kCloudTranslateEndpoint,
              bearerToken: _kCloudTranslateToken,
            )
          : null;
      final translationService = CompositeTranslationService(
        onDevice: MlKitTranslationService(),
        cloud: cloudService,
      );

      final generativeTts = _kCloudTtsEndpoint.isNotEmpty
          ? GeminiGenerativeTtsService(
              endpointUrl: _kCloudTtsEndpoint,
              bearerToken: _kCloudTtsToken,
            )
          : null;
      final ttsService = HybridTextToSpeechService(
        onDevice: DeviceTextToSpeechService(),
        generative: generativeTts,
        // Opt-in by default so clinical utterances are never sent to a cloud
        // endpoint without explicit user choice.
        cloudEnabledByDefault: false,
      );

      _controller = SessionController(
        countryLanguageService: clService,
        capabilityService: capabilityService,
        speechService: DeviceSpeechRecognitionService(),
        translationService: translationService,
        ttsService: ttsService,
        audioSessionService: NativeAudioSessionService(),
        cloudTranslationConfigured: cloudService?.isConfigured ?? false,
      );
      _ownsController = true;
    }

    _phraseService =
        widget.phraseService ??
        EmergencyPhraseService(
          translationService: _controller.translationService,
        );

    if (_controller.isInitialized && widget.skipSplashDelay) {
      _ready = true;
    } else {
      _bootstrap();
    }
  }

  Future<void> _bootstrap() async {
    await _controller.initialize();
    if (!widget.skipSplashDelay) {
      // Brief, reassuring identity beat that never blocks emergency access.
      await Future<void>.delayed(const Duration(milliseconds: 650));
    }
    if (mounted) {
      setState(() => _ready = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _controller.handleAppBackgrounded();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsController) {
      unawaited(_controller.translationService.dispose());
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Coser',
      debugShowCheckedModeBanner: false,
      theme: buildCoserTheme(),
      home: !_ready
          ? const _CoserLaunchView()
          : _enteredConversation
          ? ConversationScreen(
              controller: _controller,
              phraseService: _phraseService,
            )
          : CountryLanguageScreen(
              controller: _controller,
              onLanguageConfirmed: () {
                setState(() => _enteredConversation = true);
              },
            ),
    );
  }
}

/// Brief, friendly launch view featuring the stylized linguist illustration
/// (inspired by Eugen Coșeriu), Coser wordmark, and tagline.
class _CoserLaunchView extends StatelessWidget {
  const _CoserLaunchView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CoserColors.surfaceWhite,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Image.asset(
                  'assets/images/coser_splash_portrait.png',
                  width: 180,
                  height: 180,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.public,
                    size: 96,
                    color: CoserColors.emergencyRed,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Coser',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: CoserColors.navy,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Every voice deserves to be understood.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: CoserColors.navyMuted,
                  ),
                ),
                const SizedBox(height: 20),
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: CoserColors.emergencyRed,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
