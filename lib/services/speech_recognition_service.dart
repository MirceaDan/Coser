import 'dart:async';

import 'package:flutter/foundation.dart';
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
  bool _isUserRecording = false;
  bool _userStopped = false;
  bool _userCancelled = false;
  bool _isRestarting = false;

  final List<String> _accumulatedSegments = <String>[];
  String _currentSegmentWords = '';
  double? _latestConfidence;
  String _activeLocale = 'ro-RO';
  void Function(String partialTranscript)? _activePartialCallback;

  Timer? _maxDurationTimer;
  Timer? _restartTimer;
  Timer? _stopGraceTimer;

  /// Exposed for unit testing of continuous segment accumulation.
  @override
  bool get isListening => _isUserRecording || _speech.isListening;

  String get _combinedTranscript {
    final parts = <String>[
      ..._accumulatedSegments,
      if (_currentSegmentWords.trim().isNotEmpty) _currentSegmentWords.trim(),
    ];
    return parts.join(' ').trim();
  }

  bool get _isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _ensurePermission() async {
    var micStatus = await Permission.microphone.status;
    if (!micStatus.isGranted) {
      micStatus = await Permission.microphone.request();
    }
    if (micStatus.isPermanentlyDenied || micStatus.isRestricted) {
      throw const SpeechRecognitionException(
        SpeechFailureCode.permissionPermanentlyDenied,
        'Accesul la microfon a fost refuzat permanent. Activați-l din Setările telefonului.',
      );
    }
    if (!micStatus.isGranted) {
      throw const SpeechRecognitionException(
        SpeechFailureCode.permissionDenied,
        'Coser are nevoie de acces la microfon pentru a recunoaște și traduce vocea.',
      );
    }

    if (_isIos) {
      var speechStatus = await Permission.speech.status;
      if (!speechStatus.isGranted) {
        speechStatus = await Permission.speech.request();
      }
      if (speechStatus.isPermanentlyDenied || speechStatus.isRestricted) {
        throw const SpeechRecognitionException(
          SpeechFailureCode.permissionPermanentlyDenied,
          'Recunoașterea vocală (Speech Recognition) a fost refuzată. Activați-o din Setările iPhone.',
        );
      }
      if (!speechStatus.isGranted) {
        throw const SpeechRecognitionException(
          SpeechFailureCode.permissionDenied,
          'Coser are nevoie de permisiunea de recunoaștere vocală pentru a transcrie și traduce vocea.',
        );
      }
    }
  }

  /// Single initialization path so onError/onStatus callbacks are ALWAYS wired,
  /// even if getAvailableLocales() runs before the first recording.
  Future<bool> _ensureSpeechInitialized() async {
    if (_initialized) return true;
    final available = await _speech.initialize(
      onError: (err) => _handlePlatformError(err.errorMsg, err.permanent),
      onStatus: _handlePlatformStatus,
    );
    _initialized = available;
    return available;
  }

  @override
  Future<Set<String>> getAvailableLocales() async {
    try {
      final perm = await Permission.microphone.status;
      if (!perm.isGranted) return <String>{};
      if (_isIos) {
        final speechPerm = await Permission.speech.status;
        if (!speechPerm.isGranted) return <String>{};
      }
      final available = await _ensureSpeechInitialized();
      if (!available) return <String>{};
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
    await _ensurePermission();
    final available = await _ensureSpeechInitialized();
    if (!available) {
      throw const SpeechRecognitionException(
        SpeechFailureCode.microphoneUnavailable,
        'Serviciul de recunoaștere vocală sau microfonul nu este disponibil pe acest dispozitiv.',
      );
    }

    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      await cancelListening();
    }

    _accumulatedSegments.clear();
    _currentSegmentWords = '';
    _latestConfidence = null;
    _activeLocale = bcp47Locale;
    _activePartialCallback = onPartialResult;
    _isUserRecording = true;
    _userStopped = false;
    _userCancelled = false;
    _isRestarting = false;

    final completer = Completer<RecognitionResult>();
    _activeCompleter = completer;

    // Documented safety ceiling so a forgotten open mic cannot run indefinitely.
    _maxDurationTimer?.cancel();
    _maxDurationTimer = Timer(listenTimeout, () {
      if (_activeCompleter == completer && !completer.isCompleted) {
        stopListening();
      }
    });

    await _startListenSegment();
    return completer.future;
  }

  Future<void> _startListenSegment() async {
    if (!_isUserRecording || _userStopped || _userCancelled) return;
    if (_activeCompleter == null || _activeCompleter!.isCompleted) return;

    try {
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: _activeLocale.replaceAll('-', '_'),
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 30),
          partialResults: true,
          cancelOnError: false,
          listenMode: stt.ListenMode.dictation,
        ),
        onResult: (result) {
          if (_userCancelled) return;
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) {
            _currentSegmentWords = words;
          }
          if (result.hasConfidenceRating && result.confidence > 0) {
            _latestConfidence = result.confidence;
          }
          _activePartialCallback?.call(_combinedTranscript);

          if (result.finalResult) {
            _commitCurrentSegment();
            if (_userStopped) {
              _finalizeActiveRecognition();
            } else if (_isUserRecording) {
              _scheduleSegmentRestart();
            }
          }
        },
      );
    } catch (e) {
      if (_userStopped) {
        _finalizeActiveRecognition();
      } else if (!_userCancelled) {
        _completeWithError(
          SpeechRecognitionException(
            SpeechFailureCode.engineError,
            'Nu s-a putut porni recunoașterea vocală ($e).',
          ),
        );
      }
    }
  }

  void _commitCurrentSegment() {
    final trimmed = _currentSegmentWords.trim();
    if (trimmed.isNotEmpty) {
      _accumulatedSegments.add(trimmed);
      _currentSegmentWords = '';
    }
  }

  void _handlePlatformStatus(String statusStr) {
    if (_activeCompleter == null || _activeCompleter!.isCompleted) return;
    if (_userCancelled) return;

    if (statusStr == 'done' ||
        statusStr == 'doneNoResult' ||
        statusStr == 'notListening') {
      _commitCurrentSegment();
      if (_userStopped) {
        _finalizeActiveRecognition();
      } else if (_isUserRecording) {
        // Platform SpeechRecognizer closed after a pause or silence;
        // keep explicit RECORDING active and seamlessly restart capture.
        _scheduleSegmentRestart();
      }
    }
  }

  void _handlePlatformError(String errorMsg, bool permanent) {
    if (_activeCompleter == null || _activeCompleter!.isCompleted) return;
    if (_userCancelled) return;

    final lower = errorMsg.toLowerCase();
    final isRecoverablePauseOrSilence =
        lower.contains('no_match') ||
        lower.contains('speech_timeout') ||
        lower.contains('error_retry') ||
        lower.contains('already_active') ||
        lower.contains('connection_interrupted') ||
        lower.contains('client') ||
        lower.contains('busy') ||
        lower.contains('recognizer_busy');

    if (_userStopped) {
      _commitCurrentSegment();
      _finalizeActiveRecognition();
      return;
    }

    if (_isUserRecording && isRecoverablePauseOrSilence) {
      _commitCurrentSegment();
      _scheduleSegmentRestart(delayMs: 350);
      return;
    }

    final isPermissionError =
        lower.contains('permission') ||
        lower.contains('not_authorized') ||
        lower.contains('recognizer_disabled');

    _completeWithError(
      SpeechRecognitionException(
        isPermissionError
            ? SpeechFailureCode.permissionDenied
            : SpeechFailureCode.engineError,
        'Recunoașterea vocală a întâmpinat o eroare ($errorMsg).',
      ),
    );
  }

  void _scheduleSegmentRestart({int delayMs = 250}) {
    if (_isRestarting || !_isUserRecording || _userStopped || _userCancelled) {
      return;
    }
    _isRestarting = true;
    _restartTimer?.cancel();
    _restartTimer = Timer(Duration(milliseconds: delayMs), () async {
      _isRestarting = false;
      if (!_isUserRecording || _userStopped || _userCancelled) return;
      if (_activeCompleter == null || _activeCompleter!.isCompleted) return;
      if (!_speech.isListening) {
        await _startListenSegment();
      }
    });
  }

  void _finalizeActiveRecognition() {
    _cancelTimers();
    _isUserRecording = false;
    _commitCurrentSegment();
    final completer = _activeCompleter;
    _activeCompleter = null;
    _activePartialCallback = null;
    if (completer == null || completer.isCompleted) return;

    final cleaned = _combinedTranscript;
    if (cleaned.isEmpty) {
      completer.completeError(
        const SpeechRecognitionException(
          SpeechFailureCode.noSpeechDetected,
          'Nu a fost detectată vorbire clară. Apăsați din nou și vorbiți aproape de microfon.',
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
    _cancelTimers();
    _isUserRecording = false;
    final completer = _activeCompleter;
    _activeCompleter = null;
    _activePartialCallback = null;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(error);
    }
  }

  void _cancelTimers() {
    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;
    _restartTimer?.cancel();
    _restartTimer = null;
    _stopGraceTimer?.cancel();
    _stopGraceTimer = null;
  }

  @override
  Future<void> stopListening() async {
    if (_userStopped || _activeCompleter == null || _activeCompleter!.isCompleted) {
      return;
    }
    _userStopped = true;
    _isUserRecording = false;
    _restartTimer?.cancel();
    _maxDurationTimer?.cancel();

    final wasListening = _speech.isListening;
    if (wasListening) {
      await _speech.stop();
      // Give the OS recognizer a brief window to deliver the final result
      // before finalizing with accumulated segments.
      _stopGraceTimer?.cancel();
      _stopGraceTimer = Timer(const Duration(milliseconds: 650), () {
        if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
          _finalizeActiveRecognition();
        }
      });
    } else {
      _finalizeActiveRecognition();
    }
  }

  @override
  Future<void> cancelListening() async {
    _userCancelled = true;
    _isUserRecording = false;
    _cancelTimers();
    _accumulatedSegments.clear();
    _currentSegmentWords = '';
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
