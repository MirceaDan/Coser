# Coser Architecture & Provider Design

## Modular Architecture

Coser follows a clean, testable layered architecture with a single authoritative session state (`SessionController`):

- **Models (`lib/models/`):**
  - `country_language.dart` — `CountryRecord`, `CountryLanguageAssociation`, `LanguageRecord`, `LanguageVariant`, `WorldMapPolygon`, `SelectedLanguage`.
  - `language_capability.dart` — `LanguageCapability`, `ProcessingMode`, `TestedStatus`, `PipelineSupportStatus`.
  - `conversation_turn.dart` — `SpeakerRole`, `PipelineStage`, `RecognitionResult`, `TranslationResult`, `ConversationTurn`.
  - `emergency_phrase.dart` — `PhraseCategory` (11 categories), `EmergencyPhrase`, `ResolvedEmergencyPhrase`, `TranslationReviewStatus`.
- **Replaceable Service Interfaces (`lib/services/`):**
  - `CountryLanguageService` (`AssetCountryLanguageService`) — Loads bundled ISO 3166-1 + Unicode CLDR (`assets/data/countries_languages.json`) and Natural Earth 110m vector polygons (`assets/data/world_map.json`).
  - `LanguageCapabilityService` (`DefaultLanguageCapabilityService`) — Registry tracking ASR, MT, TTS, regional variants, required language packs, tested status, and known limitations.
  - `SpeechRecognitionService` (`DeviceSpeechRecognitionService`) — Platform ASR via `speech_to_text` with just-in-time `RECORD_AUDIO` permission handling.
  - `TranslationService` (`MlKitTranslationService`, `CloudTranslationService`, `CompositeTranslationService`) — Prefers on-device Google ML Kit neural MT (59 languages) and optionally falls back to a hospital-hosted cloud proxy configured via `--dart-define`.
  - `TextToSpeechService` (`DeviceTextToSpeechService`) — Platform TTS via `flutter_tts` with strict BCP-47 voice validation (no silent fallback to English).
  - `AudioSessionService` (`NativeAudioSessionService`) — Platform channels (`com.coser/audio_session` and `com.coser/audio_interruptions`).
  - `EmergencyPhraseService` — Curated clinical phrase library synced to the active language.
- **Authoritative State (`lib/state/session_controller.dart`):**
  - Single source of truth across map selection, conversation panels, ASR/MT/TTS configuration, and emergency phrases.
  - Monotonic `_operationEpoch` cancellation token discards late async results if the user cancels, clears the session, or switches language mid-request.
  - Duplicate-tap concurrency guard (`_operationInFlight`).
  - Never persists transcripts to disk and never logs transcripts to debug output.

## Native Audio Routing & Acoustics

### Android (API 29 / Android 10+)
Implemented in `android/app/src/main/kotlin/com/coser/coser/MainActivity.kt`:
- Uses `AudioManager` + `AudioFocusRequest` (API 26+, fully compatible with Android 10).
- Routes translated speech to the main **loudspeaker** (`isSpeakerphoneOn = true`) unless a Bluetooth or wired headset is actively connected.
- Detects Bluetooth SCO / A2DP / BLE output routes via `AudioManager.getDevices(GET_DEVICES_OUTPUTS)`.
- Reports hardware `AcousticEchoCanceler.isAvailable()` and `NoiseSuppressor.isAvailable()`.
- Emits interruption events (`incomingCall`, `audioFocusLost`) over `com.coser/audio_interruptions` so Flutter cancels active recording/playback cleanly.

### iOS
Implemented in `ios/Runner/AppDelegate.swift`:
- Configures `AVAudioSession` with `.playAndRecord`, `.voiceChat` (hardware AEC/NS during capture), `.spokenAudio` + `.overrideOutputAudioPort(.speaker)` during playback, and `.allowBluetooth` / `.allowBluetoothA2DP`.
- Observes `AVAudioSession.interruptionNotification` and `routeChangeNotification`.

## Provider Evaluation Summary

| Stage | Primary Provider | Mode | Notes |
| --- | --- | --- | --- |
| ASR | Android `SpeechRecognizer` / iOS `SFSpeechRecognizer` (`speech_to_text`) | Hybrid (on-device where packs installed, else OS cloud) | Zero extra API keys; respects device locale packs. |
| MT | Google ML Kit Translation (`google_mlkit_translation`) | On-device offline neural MT (~30 MB per language pack) | 59 languages; keeps sensitive patient speech on-device after pack download. |
| MT (Optional Fallback) | Configurable HTTP Proxy (`CloudTranslationService`) | Cloud (hospital-controlled endpoint) | Configured via `--dart-define=COSER_TRANSLATE_ENDPOINT=...`; no secrets in binary. |
| TTS | Android `TextToSpeech` / iOS `AVSpeechSynthesizer` (`flutter_tts`) | On-device | Uses installed system voices; loudspeaker playback preferred. |
