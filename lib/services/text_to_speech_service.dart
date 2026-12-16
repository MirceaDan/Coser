import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

class TextToSpeechException implements Exception {
  const TextToSpeechException(this.message);
  final String message;

  @override
  String toString() => 'TextToSpeechException: $message';
}

/// Replaceable interface for speech synthesis (TTS).
abstract class TextToSpeechService {
  Future<Set<String>> getAvailableLocales();
  Future<void> speak({required String text, required String bcp47Locale});
  Future<void> stop();
  bool get isSpeaking;
  Future<void> dispose();
}

class DeviceTextToSpeechService implements TextToSpeechService {
  DeviceTextToSpeechService({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _initialized = false;
  bool _speaking = false;
  Completer<void>? _speakCompleter;

  @override
  bool get isSpeaking => _speaking;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await _tts.awaitSpeakCompletion(true);
    await _tts.setVolume(1.0);
    await _tts.setSpeechRate(0.48); // Clear, calm clinical pacing
    await _tts.setPitch(1.0);

    _tts.setCompletionHandler(() {
      _speaking = false;
      if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
        _speakCompleter!.complete();
      }
    });

    _tts.setCancelHandler(() {
      _speaking = false;
      if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
        _speakCompleter!.complete();
      }
    });

    _tts.setErrorHandler((dynamic msg) {
      _speaking = false;
      if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
        _speakCompleter!.completeError(
          const TextToSpeechException(
            'Nu s-a putut reda sinteza vocală pe acest dispozitiv.',
          ),
        );
      }
    });

    _initialized = true;
  }

  @override
  Future<Set<String>> getAvailableLocales() async {
    try {
      await _ensureInitialized();
      final dynamic raw = await _tts.getLanguages;
      if (raw is List) {
        return raw.map((e) => e.toString().replaceAll('_', '-')).toSet();
      }
    } catch (_) {}
    return <String>{};
  }

  @override
  Future<void> speak({
    required String text,
    required String bcp47Locale,
  }) async {
    await _ensureInitialized();
    await stop();

    // Verify requested locale or its base language is available.
    // Never silently substitute English or an unrelated language.
    final isExactAvailable = await _tts.isLanguageAvailable(bcp47Locale);
    String selectedLocale = bcp47Locale;
    if (isExactAvailable != true) {
      final base = bcp47Locale.split(RegExp(r'[-_]')).first;
      final isBaseAvailable = await _tts.isLanguageAvailable(base);
      if (isBaseAvailable == true) {
        selectedLocale = base;
      } else {
        throw TextToSpeechException(
          'Nu există voce TTS instalată pentru limba $bcp47Locale. Textul tradus rămâne afișat pe ecran.',
        );
      }
    }

    await _tts.setLanguage(selectedLocale);
    _speaking = true;
    _speakCompleter = Completer<void>();

    final dynamic result = await _tts.speak(text);
    if (result != 1 && _speaking) {
      _speaking = false;
      throw const TextToSpeechException('Redarea audio a eșuat.');
    }

    if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
      await _speakCompleter!.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          _speaking = false;
        },
      );
    }
  }

  @override
  Future<void> stop() async {
    _speaking = false;
    if (_initialized) {
      await _tts.stop();
    }
    if (_speakCompleter != null && !_speakCompleter!.isCompleted) {
      _speakCompleter!.complete();
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
  }
}
