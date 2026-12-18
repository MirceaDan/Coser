import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:coser/models/conversation_turn.dart';
import 'package:coser/services/country_language_service.dart';
import 'package:coser/services/generative_tts_service.dart';
import 'package:coser/services/language_capability_service.dart';
import 'package:coser/services/text_to_speech_service.dart';
import 'package:coser/state/session_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes/mock_services.dart';

class _FakeAudioPlayer implements GenerativeAudioPlayer {
  final List<Uint8List> playedChunks = <Uint8List>[];
  int stopCalls = 0;
  Completer<void>? playGate;

  @override
  Future<void> playWavBytes(Uint8List wavBytes) async {
    playedChunks.add(wavBytes);
    final gate = playGate;
    if (gate != null) {
      playGate = null;
      await gate.future;
    }
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    final gate = playGate;
    if (gate != null && !gate.isCompleted) {
      gate.complete();
    }
  }
}

/// Minimal valid 44-byte RIFF/WAV header + 4 bytes of 16-bit mono PCM silence.
Uint8List _sampleWavBytes() {
  final bd = ByteData(48);
  // "RIFF"
  bd.setUint8(0, 0x52);
  bd.setUint8(1, 0x49);
  bd.setUint8(2, 0x46);
  bd.setUint8(3, 0x46);
  bd.setUint32(4, 40, Endian.little);
  // "WAVE"
  bd.setUint8(8, 0x57);
  bd.setUint8(9, 0x41);
  bd.setUint8(10, 0x56);
  bd.setUint8(11, 0x45);
  // "fmt "
  bd.setUint8(12, 0x66);
  bd.setUint8(13, 0x6D);
  bd.setUint8(14, 0x74);
  bd.setUint8(15, 0x20);
  bd.setUint32(16, 16, Endian.little);
  bd.setUint16(20, 1, Endian.little); // PCM
  bd.setUint16(22, 1, Endian.little); // mono
  bd.setUint32(24, 24000, Endian.little); // 24 kHz
  bd.setUint32(28, 48000, Endian.little);
  bd.setUint16(32, 2, Endian.little);
  bd.setUint16(34, 16, Endian.little); // 16-bit
  // "data"
  bd.setUint8(36, 0x64);
  bd.setUint8(37, 0x61);
  bd.setUint8(38, 0x74);
  bd.setUint8(39, 0x61);
  bd.setUint32(40, 4, Endian.little);
  return bd.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GeminiTtsLanguageRegistry', () {
    test(
      'selects Flash-Lite for fast-tier languages, Flash for Flash-only languages, and null for unsupported languages',
      () {
        // Fast-tier (103 languages) -> Flash-Lite
        for (final loc in <String>[
          'ro-RO',
          'en-US',
          'de-DE',
          'de-AT',
          'es-ES',
          'bn',
        ]) {
          expect(
            GeminiTtsLanguageRegistry.selectBestModel(loc),
            GeminiTtsLanguageRegistry.flashLiteModelId,
            reason: '$loc should select Flash-Lite',
          );
        }

        // Flash-only (29 additional languages, including Dzongkha & Finnish) -> Flash
        for (final loc in <String>['dz', 'fi-FI', 'sv-SE', 'th-TH', 'sq-AL']) {
          expect(
            GeminiTtsLanguageRegistry.selectBestModel(loc),
            GeminiTtsLanguageRegistry.flashModelId,
            reason: '$loc should escalate to Gemini 3.8 Flash TTS',
          );
        }

        // Unsupported by Gemini 3.8 TTS -> null (must route to local fallback)
        for (final loc in <String>['uk-UA', 'ur-PK', 'cy', 'ga', 'eo']) {
          expect(
            GeminiTtsLanguageRegistry.supportsLanguage(loc),
            isFalse,
            reason: '$loc is not in the official Gemini 3.8 TTS table',
          );
          expect(GeminiTtsLanguageRegistry.selectBestModel(loc), isNull);
        }
      },
    );
  });

  group('GeminiGenerativeTtsService', () {
    test(
      'submits verbatim translated text and decodes Gemini generateContent base64 WAV response',
      () async {
        final wav = _sampleWavBytes();
        Map<String, dynamic>? sentBody;
        final mockClient = MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.headers['Authorization'], 'Bearer test-token');
          sentBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode(<String, dynamic>{
              'candidates': <dynamic>[
                <String, dynamic>{
                  'content': <String, dynamic>{
                    'parts': <dynamic>[
                      <String, dynamic>{
                        'inlineData': <String, dynamic>{
                          'mimeType': 'audio/wav',
                          'data': base64Encode(wav),
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        });

        final player = _FakeAudioPlayer();
        final service = GeminiGenerativeTtsService(
          endpointUrl: 'https://eu-proxy.example.org/v1/tts',
          bearerToken: 'test-token',
          httpClient: mockClient,
          audioPlayer: player,
        );

        await service.speak(
          text: 'Unde vă doare?',
          bcp47Locale: 'ro-RO',
        );

        expect(sentBody?['text'], 'Unde vă doare?');
        expect(sentBody?['targetBcp47'], 'ro-RO');
        expect(sentBody?['model'], GeminiTtsLanguageRegistry.flashLiteModelId);
        expect(sentBody?['speakingStyle'], contains('verbatim'));
        expect(player.playedChunks.length, 1);
        expect(player.playedChunks.single, wav);
      },
    );

    test('decodes direct audio/wav binary proxy responses', () async {
      final wav = _sampleWavBytes();
      final mockClient = MockClient(
        (_) async => http.Response.bytes(
          wav,
          200,
          headers: <String, String>{'content-type': 'audio/wav'},
        ),
      );
      final player = _FakeAudioPlayer();
      final service = GeminiGenerativeTtsService(
        endpointUrl: 'https://eu-proxy.example.org/v1/tts',
        httpClient: mockClient,
        audioPlayer: player,
      );

      await service.speak(text: 'আপনার কোথায় ব্যথা হচ্ছে?', bcp47Locale: 'bn');
      expect(player.playedChunks.length, 1);
      expect(player.playedChunks.single, wav);
    });

    test(
      'handles HTTP 429 rate limits, network errors, timeouts, and malformed payloads cleanly',
      () async {
        final player = _FakeAudioPlayer();

        // 429 rate limit
        final rateLimitSvc = GeminiGenerativeTtsService(
          endpointUrl: 'https://eu-proxy.example.org/v1/tts',
          httpClient: MockClient((_) async => http.Response('rate limit', 429)),
          audioPlayer: player,
        );
        await expectLater(
          () => rateLimitSvc.speak(text: 'Test', bcp47Locale: 'ro-RO'),
          throwsA(
            isA<TextToSpeechException>().having(
              (e) => e.message,
              'message',
              contains('429'),
            ),
          ),
        );

        // Network failure
        final offlineSvc = GeminiGenerativeTtsService(
          endpointUrl: 'https://eu-proxy.example.org/v1/tts',
          httpClient: MockClient(
            (_) async => throw const SocketException('No internet'),
          ),
          audioPlayer: player,
        );
        await expectLater(
          () => offlineSvc.speak(text: 'Test', bcp47Locale: 'ro-RO'),
          throwsA(isA<TextToSpeechException>()),
        );

        // Timeout
        final timeoutSvc = GeminiGenerativeTtsService(
          endpointUrl: 'https://eu-proxy.example.org/v1/tts',
          requestTimeout: const Duration(milliseconds: 20),
          httpClient: MockClient((_) async {
            await Future<void>.delayed(const Duration(milliseconds: 200));
            return http.Response('', 200);
          }),
          audioPlayer: player,
        );
        await expectLater(
          () => timeoutSvc.speak(text: 'Test', bcp47Locale: 'ro-RO'),
          throwsA(
            isA<TextToSpeechException>().having(
              (e) => e.message,
              'message',
              contains('timeout'),
            ),
          ),
        );

        // Malformed JSON
        final badJsonSvc = GeminiGenerativeTtsService(
          endpointUrl: 'https://eu-proxy.example.org/v1/tts',
          httpClient: MockClient(
            (_) async => http.Response(
              '{"not_audio": true}',
              200,
              headers: <String, String>{'content-type': 'application/json'},
            ),
          ),
          audioPlayer: player,
        );
        await expectLater(
          () => badJsonSvc.speak(text: 'Test', bcp47Locale: 'ro-RO'),
          throwsA(isA<TextToSpeechException>()),
        );
      },
    );
  });

  group('HybridTextToSpeechService & SessionController integration', () {
    test(
      'uses cloud generative TTS when opted in, falls back to local TTS on network failure or unsupported language (uk), and honors opt-out',
      () async {
        final wav = _sampleWavBytes();
        var failCloud = false;
        final mockClient = MockClient((_) async {
          if (failCloud) throw const SocketException('Offline');
          return http.Response.bytes(
            wav,
            200,
            headers: <String, String>{'content-type': 'audio/wav'},
          );
        });

        final player = _FakeAudioPlayer();
        final localTts = MockTextToSpeechService();
        final genTts = GeminiGenerativeTtsService(
          endpointUrl: 'https://eu-proxy.example.org/v1/tts',
          httpClient: mockClient,
          audioPlayer: player,
        );
        final hybrid = HybridTextToSpeechService(
          onDevice: localTts,
          generative: genTts,
          cloudEnabledByDefault: false,
        );

        final clService = AssetCountryLanguageService();
        final capService = DefaultLanguageCapabilityService(clService);
        final speech = MockSpeechRecognitionService();
        final mt = MockTranslationService();
        final audio = MockAudioSessionService();

        final controller = SessionController(
          countryLanguageService: clService,
          capabilityService: capService,
          speechService: speech,
          translationService: mt,
          ttsService: hybrid,
          audioSessionService: audio,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        expect(controller.isCloudTtsConfigured, isTrue);
        expect(controller.isCloudTtsEnabled, isFalse);

        final en = clService.findLanguageByCode('en')!;
        await controller.selectPatientLanguage(language: en);

        // 1. Default opt-out: uses local on-device TTS.
        speech.nextTranscript = 'Unde vă doare?';
        await controller.startSpeaking(SpeakerRole.doctor);
        expect(hybrid.lastPlaybackSource, TtsEngineSource.onDevice);
        expect(localTts.spokenLog.length, 1);
        expect(player.playedChunks, isEmpty);

        // 2. Explicit user opt-in: automatically speaks via cloud generative TTS.
        await controller.setCloudTtsEnabled(true);
        expect(controller.isCloudTtsEnabled, isTrue);

        await controller.startSpeaking(SpeakerRole.doctor);
        expect(controller.stage, PipelineStage.ready);
        expect(hybrid.lastPlaybackSource, TtsEngineSource.cloudGenerative);
        expect(player.playedChunks.length, 1);

        // 3. Offline / cloud failure: seamlessly falls back to local TTS without losing speech.
        failCloud = true;
        await controller.startSpeaking(SpeakerRole.doctor);
        expect(controller.stage, PipelineStage.ready);
        expect(hybrid.lastPlaybackSource, TtsEngineSource.onDevice);
        expect(localTts.spokenLog.length, 2);

        // 4. Language outside Gemini 3.8 TTS (Ukrainian `uk`): routes directly to local TTS.
        failCloud = false;
        await hybrid.speak(text: 'Де болить?', bcp47Locale: 'uk-UA');
        expect(hybrid.lastPlaybackSource, TtsEngineSource.onDevice);
        expect(localTts.spokenLog.last.locale, 'uk-UA');
      },
    );
  });

  group('iOS native TTS support channel parity', () {
    test(
      'NativeWavAudioPlayer converts MissingPluginException into TextToSpeechException for clean hybrid fallback',
      () async {
        const channel = MethodChannel('com.coser/test_missing_tts_support');
        final player = NativeWavAudioPlayer(channel: channel);
        await expectLater(
          () => player.playWavBytes(_sampleWavBytes()),
          throwsA(
            isA<TextToSpeechException>().having(
              (e) => e.code,
              'code',
              TtsFailureCode.playbackFailed,
            ),
          ),
        );
      },
    );

    test(
      'DeviceTextToSpeechService enables native diagnoseLocale and settings intents on iOS',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        const channel = MethodChannel('com.coser/test_ios_tts_support');
        final calledMethods = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calledMethods.add(call.method);
              switch (call.method) {
                case 'diagnoseLocale':
                  return <String, dynamic>{
                    'status': 'available',
                    'resolvedLocale': 'ro-RO',
                    'recommendedEngine': 'apple.avspeech',
                    'defaultEngine': 'apple.avspeech',
                    'installedEngines': <String>['apple.avspeech'],
                    'hasOfflineVoice': true,
                    'canInstallData': true,
                  };
                case 'openInstallTtsData':
                case 'openTtsSettings':
                  return true;
                default:
                  return null;
              }
            });
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final service = DeviceTextToSpeechService(supportChannel: channel);
        expect(await service.openInstallVoiceData(), isTrue);
        expect(await service.openTtsSettings(), isTrue);
        expect(
          calledMethods,
          containsAllInOrder(<String>['openInstallTtsData', 'openTtsSettings']),
        );
      },
    );
  });
}
