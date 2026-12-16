import 'dart:async';

import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/conversation_turn.dart';

enum SpeechFailureCode {
  permissionDenied,
  permissionPermanentlyDenied,
  microphoneUnavailable,
  localeUnsupported,
  noSpeechDetected,
  timeout,
  cancelled,
  engineError,
}

class SpeechRecognitionException implements Exception {
  const SpeechRecognitionException(this.code, this.message);

  final SpeechFailureCode code;
  final String message;

  @override
  String toString() => 'SpeechRecognitionException($code): $message';
}

/// Replaceable interface for speech recognition (ASR).
abstract class SpeechRecognitionService {
  Future<Set<String>> getAvailableLocales();
  Future<RecognitionResult> recognizeSpeech({
    required String bcp47Locale,
    required Duration listenTimeout,
    void Function(String partialTranscript)? onPartialResult,
  });
  Future<void> stopListening();
  Future<void> cancelListening();
  bool get isListening;
}

class DeviceSpeechRecognitionService implements SpeechRecognitionService {
  DeviceSpeechRecognitionService({stt.SpeechToText? speechToText})
    : _speech = speechToText ?? stt.SpeechToText();

  final stt.SpeechToText _speech;
  bool _initialized = false;
  Completer<RecognitionResult>? _activeCompleter;
  String _latestWords = '';
  double? _latestConfidence;
  String _activeLocale = 'ro-RO';
  Timer? _timeoutTimer;

  @override
  bool get isListening => _speech.isListening;

  Future<void> _ensurePermissionAndInit() async {
    final status = await Permission.microphone.request();
    if (status.isPermanentlyDenied) {
      throw const SpeechRecognitionException(
        SpeechFailureCode.permissionPermanentlyDenied,
        'Accesul la microfon a fost refuzat permanent. Activați-l din Setările telefonului.',
      );
    }
    if (!status.isGranted) {
      throw const SpeechRecognitionException(
        SpeechFailureCode.permissionDenied,
        'Coser are nevoie de acces la microfon pentru a recunoaște și traduce vocea.',
      );
    }

    if (!_initialized) {
      final available = await _speech.initialize(
        onError: (err) {
          _completeWithError(
            SpeechRecognitionException(
              err.errorMsg.contains('no_match') ||
                      err.errorMsg.contains('speech_timeout')
                  ? SpeechFailureCode.noSpeechDetected
                  : SpeechFailureCode.engineError,
              'Recunoașterea vocală a întâmpinat o eroare (${err.errorMsg}).',
            ),
          );
        },
        onStatus: (statusStr) {
          if ((statusStr == 'done' || statusStr == 'notListening') &&
              _activeCompleter != null &&
              !_activeCompleter!.isCompleted) {
            _finalizeActiveRecognition();
          }
        },
      );
      if (!available) {
        throw const SpeechRecognitionException(
          SpeechFailureCode.microphoneUnavailable,
          'Serviciul de recunoaștere vocală sau microfonul nu este disponibil pe acest dispozitiv.',
        );
      }
      _initialized = true;
    }
  }

  @override
  Future<Set<String>> getAvailableLocales() async {
    try {
      if (!_initialized) {
        final perm = await Permission.microphone.status;
        if (!perm.isGranted) return <String>{};
        _initialized = await _speech.initialize();
      }
      if (!_initialized) return <String>{};
      final locales = await _speech.locales();
      return locales.map((l) => l.localeId.replaceAll('_', '-')).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  @override
  Future<RecognitionResult> recognizeSpeech({
    required String bcp47Locale,
    required Duration listenTimeout,
    void Function(String partialTranscript)? onPartialResult,
  }) async {
    await _ensurePermissionAndInit();
    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      await cancelListening();
    }

    _latestWords = '';
    _latestConfidence = null;
    _activeLocale = bcp47Locale;
    final completer = Completer<RecognitionResult>();
    _activeCompleter = completer;

    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(listenTimeout, () async {
      if (_activeCompleter == completer && !completer.isCompleted) {
        await _speech.stop();
        if (_latestWords.trim().isNotEmpty) {
          _finalizeActiveRecognition();
        } else {
          _completeWithError(
            const SpeechRecognitionException(
              SpeechFailureCode.timeout,
              'Timpul de ascultare a expirat fără a detecta vorbire inteligibilă.',
            ),
          );
        }
      }
    });

    await _speech.listen(
      listenOptions: stt.SpeechListenOptions(
        localeId: bcp47Locale.replaceAll('-', '_'),
        listenFor: listenTimeout,
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
        listenMode: stt.ListenMode.dictation,
      ),
      onResult: (result) {
        _latestWords = result.recognizedWords;
        if (result.hasConfidenceRating && result.confidence > 0) {
          _latestConfidence = result.confidence;
        }
        onPartialResult?.call(_latestWords);
        if (result.finalResult) {
          _finalizeActiveRecognition();
        }
      },
    );

    return completer.future;
  }

  void _finalizeActiveRecognition() {
    _timeoutTimer?.cancel();
    final completer = _activeCompleter;
    _activeCompleter = null;
    if (completer == null || completer.isCompleted) return;

    final cleaned = _latestWords.trim();
    if (cleaned.isEmpty) {
      completer.completeError(
        const SpeechRecognitionException(
          SpeechFailureCode.noSpeechDetected,
          'Nu a fost detectată vorbire clară. Vă rugăm să repetați.',
        ),
      );
      return;
    }

    completer.complete(
      RecognitionResult(
        transcript: cleaned,
        bcp47: _activeLocale,
        confidence: _latestConfidence,
        lowConfidenceWarning:
            _latestConfidence != null && _latestConfidence! < 0.65,
      ),
    );
  }

  void _completeWithError(SpeechRecognitionException error) {
    _timeoutTimer?.cancel();
    final completer = _activeCompleter;
    _activeCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(error);
    }
  }

  @override
  Future<void> stopListening() async {
    _timeoutTimer?.cancel();
    if (_speech.isListening) {
      await _speech.stop();
    }
    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      _finalizeActiveRecognition();
    }
  }

  @override
  Future<void> cancelListening() async {
    _timeoutTimer?.cancel();
    if (_speech.isListening) {
      await _speech.cancel();
    }
    _completeWithError(
      const SpeechRecognitionException(
        SpeechFailureCode.cancelled,
        'Înregistrarea a fost anulată.',
      ),
    );
  }
}
