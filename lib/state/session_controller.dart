import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/conversation_turn.dart';
import '../models/country_language.dart';
import '../models/language_capability.dart';
import '../services/audio_session_service.dart';
import '../services/country_language_service.dart';
import '../services/language_capability_service.dart';
import '../services/speech_recognition_service.dart';
import '../services/text_to_speech_service.dart';
import '../services/translation_service.dart';

/// Single authoritative session state for Coser.
/// Guarantees that country selection, active patient language, regional variant,
/// ASR/MT/TTS configuration, transcripts, and emergency phrases never diverge.
class SessionController extends ChangeNotifier {
  SessionController({
    required this.countryLanguageService,
    required this.capabilityService,
    required this.speechService,
    required this.translationService,
    required this.ttsService,
    required this.audioSessionService,
    this.cloudTranslationConfigured = false,
    this.listenTimeout = const Duration(seconds: 120),
    this.reviewBeforeTranslate = false,
  }) {
    _interruptionSub = audioSessionService.interruptions.listen(
      _handleAudioInterruption,
    );
  }

  final CountryLanguageService countryLanguageService;
  final LanguageCapabilityService capabilityService;
  final SpeechRecognitionService speechService;
  final TranslationService translationService;
  final TextToSpeechService ttsService;
  final AudioSessionService audioSessionService;
  final bool cloudTranslationConfigured;
  final Duration listenTimeout;

  /// When true, doctor/patient can review, repeat, or discard the transcript
  /// before triggering MT + TTS.
  bool reviewBeforeTranslate;

  StreamSubscription<AudioInterruptionReason>? _interruptionSub;

  bool _initialized = false;
  CountryRecord? _selectedCountry;
  SelectedLanguage? _selectedLanguage;
  bool _isLanguageConfirmed = false;
  LanguageCapability? _capability;
  AudioCapabilitiesInfo? _audioCapabilities;

  Set<String>? _deviceAsrLocales;
  Set<String>? _deviceTtsLocales;

  PipelineStage _stage = PipelineStage.ready;
  SpeakerRole? _activeSpeaker;
  String _partialTranscript = '';
  RecognitionResult? _pendingReviewRecognition;
  SpeakerRole? _pendingReviewSpeaker;
  String? _statusMessage;
  String? _errorMessage;
  bool _permissionPermanentlyDenied = false;
  bool _isDownloadingModels = false;
  String? _downloadingModelCode;

  /// Monotonically incremented on cancel, language change, or session clear
  /// so in-flight async ASR/MT/TTS results are discarded safely.
  int _operationEpoch = 0;
  bool _operationInFlight = false;
  int _turnCounter = 0;
  DateTime? _recordingStartedAt;
  Timer? _recordingTickTimer;
  Duration _recordingElapsed = Duration.zero;

  /// Lightweight in-memory conversation history; never persisted to disk.
  final List<ConversationTurn> _history = <ConversationTurn>[];

  bool get isInitialized => _initialized;
  CountryRecord? get selectedCountry => _selectedCountry;
  SelectedLanguage? get selectedLanguage => _selectedLanguage;
  bool get isLanguageConfirmed => _isLanguageConfirmed;
  LanguageCapability? get capability => _capability;
  AudioCapabilitiesInfo? get audioCapabilities => _audioCapabilities;
  PipelineStage get stage => _stage;
  SpeakerRole? get activeSpeaker => _activeSpeaker;
  String get partialTranscript => _partialTranscript;
  RecognitionResult? get pendingReviewRecognition => _pendingReviewRecognition;
  SpeakerRole? get pendingReviewSpeaker => _pendingReviewSpeaker;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  bool get permissionPermanentlyDenied => _permissionPermanentlyDenied;
  bool get isDownloadingModels => _isDownloadingModels;
  String? get downloadingModelCode => _downloadingModelCode;
  bool get isBusy => _operationInFlight;
  Duration get recordingElapsed => _recordingElapsed;
  List<ConversationTurn> get history =>
      List<ConversationTurn>.unmodifiable(_history);

  ConversationTurn? get latestDoctorTurn {
    for (final turn in _history.reversed) {
      if (turn.speaker == SpeakerRole.doctor) return turn;
    }
    return null;
  }

  ConversationTurn? get latestPatientTurn {
    for (final turn in _history.reversed) {
      if (turn.speaker == SpeakerRole.patient) return turn;
    }
    return null;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    await countryLanguageService.initialize();
    _audioCapabilities = await audioSessionService.queryCapabilities();
    await refreshDeviceLocales();
    _initialized = true;
    notifyListeners();
  }

  Future<void> refreshDeviceLocales() async {
    final asr = await speechService.getAvailableLocales();
    final tts = await ttsService.getAvailableLocales();
    if (asr.isNotEmpty) _deviceAsrLocales = asr;
    if (tts.isNotEmpty) _deviceTtsLocales = tts;
    _recomputeCapability();
    notifyListeners();
  }

  void setReviewBeforeTranslate(bool value) {
    reviewBeforeTranslate = value;
    notifyListeners();
  }

  /// Selecting a country updates the selected country WITHOUT silently
  /// overwriting the active patient language during an active session.
  void selectCountry(CountryRecord country) {
    _selectedCountry = country;
    notifyListeners();
  }

  /// Explicitly sets and confirms the patient language (and optional regional variant).
  /// Cancels any pending ASR/MT/TTS operations safely to prevent wrong-language translations.
  Future<void> selectPatientLanguage({
    required LanguageRecord language,
    String? bcp47Override,
    String? variantLabelRo,
    CountryRecord? associatedCountry,
    bool confirmedByPhysician = true,
  }) async {
    if (_operationInFlight || _stage == PipelineStage.listening) {
      await cancelCurrentOperation(silent: true);
    } else {
      _operationEpoch++;
    }

    if (associatedCountry != null) {
      _selectedCountry = associatedCountry;
    }

    final resolvedBcp47 =
        bcp47Override ??
        capabilityService.resolveBestLocale(
          language,
          country: associatedCountry ?? _selectedCountry,
          deviceAsrLocales: _deviceAsrLocales,
          deviceTtsLocales: _deviceTtsLocales,
        );
    _selectedLanguage = SelectedLanguage(
      language: language,
      bcp47: resolvedBcp47,
      variantLabelRo: variantLabelRo,
    );
    _isLanguageConfirmed = confirmedByPhysician;
    _pendingReviewRecognition = null;
    _pendingReviewSpeaker = null;
    _errorMessage = null;
    _recomputeCapability();

    if (_capability?.pipelineStatus == PipelineSupportStatus.unsupported) {
      _stage = PipelineStage.unsupported;
      _statusMessage =
          'Traducerea pentru ${language.nameRo} nu este disponibilă.';
    } else {
      _stage = PipelineStage.ready;
      _statusMessage =
          'Limba activă: ${_selectedLanguage!.displayLabelRo} ($resolvedBcp47)';
      if (translationService.supportsLanguagePair('ro', language.code)) {
        unawaited(
          _prewarmTranslationModels(
            sourceCode: 'ro',
            targetCode: language.code,
            epoch: _operationEpoch,
          ),
        );
      }
    }
    notifyListeners();
  }

  Future<void> _prewarmTranslationModels({
    required String sourceCode,
    required String targetCode,
    required int epoch,
  }) async {
    try {
      await translationService.ensureModelsReady(
        sourceLanguageCode: sourceCode,
        targetLanguageCode: targetCode,
        onDownloadingModel: (code) {
          if (_operationEpoch != epoch) return;
          _isDownloadingModels = true;
          _downloadingModelCode = code;
          _statusMessage =
              'Se descarcă pachetul offline de traducere ($code)...';
          notifyListeners();
        },
      );
      if (_operationEpoch != epoch) return;
      if (_isDownloadingModels) {
        _isDownloadingModels = false;
        _downloadingModelCode = null;
        final sel = _selectedLanguage;
        if (sel != null && _stage == PipelineStage.ready) {
          _statusMessage =
              'Pachetul offline este pregătit: ${sel.displayLabelRo} (${sel.bcp47})';
        }
        notifyListeners();
      }
    } on TranslationException catch (e) {
      if (_operationEpoch != epoch) return;
      _isDownloadingModels = false;
      _downloadingModelCode = null;
      if (_stage == PipelineStage.ready) {
        _statusMessage = e.message;
      }
      notifyListeners();
    } catch (_) {
      if (_operationEpoch != epoch) return;
      _isDownloadingModels = false;
      _downloadingModelCode = null;
      notifyListeners();
    }
  }

  void _recomputeCapability() {
    final sel = _selectedLanguage;
    if (sel == null) {
      _capability = null;
      return;
    }
    _capability = capabilityService.assessLanguage(
      sel.language,
      bcp47Override: sel.bcp47,
      deviceAsrLocales: _deviceAsrLocales,
      deviceTtsLocales: _deviceTtsLocales,
      cloudTranslationConfigured: cloudTranslationConfigured,
    );
  }

  /// Starts push-to-talk recording for either Doctor (Romanian) or Patient (selected language).
  /// Guards against duplicate taps and ensures TTS is stopped before recording.
  Future<void> startSpeaking(SpeakerRole speaker) async {
    if (_operationInFlight) {
      // Prevent duplicate concurrent requests from rapid taps.
      return;
    }
    final sel = _selectedLanguage;
    final cap = _capability;
    if (sel == null || cap == null) {
      _errorMessage = 'Selectați mai întâi limba pacientului.';
      notifyListeners();
      return;
    }

    if (!cap.translationAvailable) {
      _stage = PipelineStage.unsupported;
      _errorMessage =
          'Limba ${sel.displayLabelRo} nu este suportată de motorul de traducere. Coser nu o va înlocui cu engleza.';
      notifyListeners();
      return;
    }

    if (speaker == SpeakerRole.patient && !cap.asrAvailable) {
      _stage = PipelineStage.unsupported;
      _errorMessage =
          'Recunoașterea vocală nu este disponibilă pentru ${sel.displayLabelRo}. Folosiți frazele de urgență sau modul unidirecțional.';
      notifyListeners();
      return;
    }

    _operationInFlight = true;
    final epoch = ++_operationEpoch;
    _activeSpeaker = speaker;
    _partialTranscript = '';
    _pendingReviewRecognition = null;
    _pendingReviewSpeaker = null;
    _errorMessage = null;
    _permissionPermanentlyDenied = false;
    _stage = PipelineStage.listening;
    _startRecordingTimer();
    notifyListeners();

    try {
      // Prevent TTS playback from being captured as a new user utterance.
      await ttsService.stop();
      _audioCapabilities = await audioSessionService.configureForRecording();

      final listenLocale = speaker == SpeakerRole.doctor ? 'ro-RO' : sel.bcp47;
      final recognition = await speechService.recognizeSpeech(
        bcp47Locale: listenLocale,
        listenTimeout: listenTimeout,
        onPartialResult: (partial) {
          if (_operationEpoch != epoch) return;
          _partialTranscript = partial;
          notifyListeners();
        },
      );

      _stopRecordingTimer();
      if (_operationEpoch != epoch) return;

      if (reviewBeforeTranslate) {
        _pendingReviewRecognition = recognition;
        _pendingReviewSpeaker = speaker;
        _stage = PipelineStage.reviewingTranscript;
        _operationInFlight = false;
        notifyListeners();
        return;
      }

      await _translateAndPlay(
        speaker: speaker,
        recognition: recognition,
        epoch: epoch,
      );
    } on SpeechRecognitionException catch (e) {
      _stopRecordingTimer();
      if (_operationEpoch != epoch) return;
      if (e.code == SpeechFailureCode.cancelled) {
        _stage = PipelineStage.cancelled;
        _statusMessage = 'Înregistrare anulată.';
      } else {
        _stage = PipelineStage.failed;
        _errorMessage = e.message;
        _permissionPermanentlyDenied =
            e.code == SpeechFailureCode.permissionPermanentlyDenied;
      }
    } catch (_) {
      _stopRecordingTimer();
      if (_operationEpoch != epoch) return;
      _stage = PipelineStage.failed;
      _errorMessage = 'Eroare neașteptată la recunoașterea vocală.';
    } finally {
      _stopRecordingTimer();
      if (_operationEpoch == epoch &&
          _stage != PipelineStage.reviewingTranscript) {
        _operationInFlight = false;
        _activeSpeaker = null;
      }
      notifyListeners();
    }
  }

  void _startRecordingTimer() {
    _recordingTickTimer?.cancel();
    _recordingStartedAt = DateTime.now();
    _recordingElapsed = Duration.zero;
    _recordingTickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_recordingStartedAt == null || _stage != PipelineStage.listening) {
        _stopRecordingTimer();
        return;
      }
      _recordingElapsed = DateTime.now().difference(_recordingStartedAt!);
      notifyListeners();
    });
  }

  void _stopRecordingTimer() {
    _recordingTickTimer?.cancel();
    _recordingTickTimer = null;
    _recordingStartedAt = null;
    _recordingElapsed = Duration.zero;
  }

  /// Stops active listening explicitly and processes the captured transcript.
  Future<void> stopListening() async {
    if (_stage != PipelineStage.listening) return;
    _stopRecordingTimer();
    _stage = PipelineStage.processingSpeech;
    notifyListeners();
    await speechService.stopListening();
  }

  /// Approves a reviewed transcript and runs MT + TTS.
  Future<void> approvePendingTranscript() async {
    final rec = _pendingReviewRecognition;
    final speaker = _pendingReviewSpeaker;
    if (rec == null || speaker == null || _operationInFlight) return;

    _operationInFlight = true;
    final epoch = ++_operationEpoch;
    _pendingReviewRecognition = null;
    _pendingReviewSpeaker = null;
    _activeSpeaker = speaker;
    notifyListeners();

    try {
      await _translateAndPlay(speaker: speaker, recognition: rec, epoch: epoch);
    } finally {
      if (_operationEpoch == epoch) {
        _operationInFlight = false;
        _activeSpeaker = null;
      }
      notifyListeners();
    }
  }

  /// Discards a transcript awaiting review.
  void discardPendingTranscript() {
    _pendingReviewRecognition = null;
    _pendingReviewSpeaker = null;
    _partialTranscript = '';
    _stage = PipelineStage.ready;
    _statusMessage = 'Transcriere eliminată.';
    notifyListeners();
  }

  Future<void> _translateAndPlay({
    required SpeakerRole speaker,
    required RecognitionResult recognition,
    required int epoch,
  }) async {
    final sel = _selectedLanguage;
    if (sel == null) return;

    final sourceCode = speaker == SpeakerRole.doctor ? 'ro' : sel.language.code;
    final sourceBcp47 = speaker == SpeakerRole.doctor ? 'ro-RO' : sel.bcp47;
    final targetCode = speaker == SpeakerRole.doctor ? sel.language.code : 'ro';
    final targetBcp47 = speaker == SpeakerRole.doctor ? sel.bcp47 : 'ro-RO';

    _stage = PipelineStage.translating;
    notifyListeners();

    final turnId = 'turn_${++_turnCounter}';
    try {
      final translation = await translationService.translate(
        text: recognition.transcript,
        sourceLanguageCode: sourceCode,
        targetLanguageCode: targetCode,
        onDownloadingModel: (code) {
          if (_operationEpoch != epoch) return;
          _isDownloadingModels = true;
          _downloadingModelCode = code;
          _stage = PipelineStage.downloadingModels;
          _statusMessage =
              'Se descarcă pachetul offline de traducere ($code)...';
          notifyListeners();
        },
      );

      if (_operationEpoch != epoch) return;
      _isDownloadingModels = false;
      _downloadingModelCode = null;
      _stage = PipelineStage.translating;

      var turn = ConversationTurn(
        id: turnId,
        speaker: speaker,
        sourceLanguageCode: sourceCode,
        sourceBcp47: sourceBcp47,
        targetLanguageCode: targetCode,
        targetBcp47: targetBcp47,
        originalTranscript: recognition.transcript,
        translatedText: translation.translatedText,
        timestamp: DateTime.now(),
        confidence: recognition.confidence,
        lowConfidenceWarning: recognition.lowConfidenceWarning,
        translationProvider: translation.providerName,
        isOnDeviceTranslation: translation.isOnDevice,
      );
      _history.add(turn);

      // Play translated speech through loudspeaker if TTS is supported.
      final canSpeakTarget =
          speaker == SpeakerRole.patient || (_capability?.ttsAvailable ?? true);
      if (canSpeakTarget) {
        _stage = PipelineStage.playingAudio;
        notifyListeners();
        try {
          _audioCapabilities = await audioSessionService
              .configureForLoudspeakerPlayback();
          await ttsService.speak(
            text: translation.translatedText,
            bcp47Locale: targetBcp47,
          );
          if (_operationEpoch != epoch) return;
          _history[_history.length - 1] = turn.copyWith(ttsPlayed: true);
        } on TextToSpeechException catch (ttsErr) {
          if (_operationEpoch != epoch) return;
          _history[_history.length - 1] = turn.copyWith(
            errorMessage: ttsErr.message,
          );
          _errorMessage = ttsErr.message;
        }
      }

      if (_operationEpoch != epoch) return;
      _stage = PipelineStage.ready;
      _partialTranscript = '';
      _statusMessage = null;
    } on TranslationException catch (e) {
      if (_operationEpoch != epoch) return;
      _isDownloadingModels = false;
      _downloadingModelCode = null;
      // Preserve original transcript on translation failure!
      _history.add(
        ConversationTurn(
          id: turnId,
          speaker: speaker,
          sourceLanguageCode: sourceCode,
          sourceBcp47: sourceBcp47,
          targetLanguageCode: targetCode,
          targetBcp47: targetBcp47,
          originalTranscript: recognition.transcript,
          translatedText: null,
          timestamp: DateTime.now(),
          confidence: recognition.confidence,
          lowConfidenceWarning: recognition.lowConfidenceWarning,
          errorMessage: e.message,
        ),
      );
      _stage = e.code == TranslationFailureCode.unsupportedLanguage
          ? PipelineStage.unsupported
          : PipelineStage.failed;
      _errorMessage = e.message;
    } catch (_) {
      if (_operationEpoch != epoch) return;
      _isDownloadingModels = false;
      _downloadingModelCode = null;
      const fallbackMsg = 'Eroare neașteptată în timpul traducerii.';
      _history.add(
        ConversationTurn(
          id: turnId,
          speaker: speaker,
          sourceLanguageCode: sourceCode,
          sourceBcp47: sourceBcp47,
          targetLanguageCode: targetCode,
          targetBcp47: targetBcp47,
          originalTranscript: recognition.transcript,
          translatedText: null,
          timestamp: DateTime.now(),
          confidence: recognition.confidence,
          lowConfidenceWarning: recognition.lowConfidenceWarning,
          errorMessage: fallbackMsg,
        ),
      );
      _stage = PipelineStage.failed;
      _errorMessage = fallbackMsg;
    }
  }

  /// Replays a translated utterance (or emergency phrase) via loudspeaker.
  Future<void> playText({
    required String text,
    required String bcp47Locale,
  }) async {
    if (_operationInFlight) return;
    _operationInFlight = true;
    final epoch = ++_operationEpoch;
    _errorMessage = null;
    _stage = PipelineStage.playingAudio;
    notifyListeners();

    try {
      await speechService.cancelListening();
      _audioCapabilities = await audioSessionService
          .configureForLoudspeakerPlayback();
      await ttsService.speak(text: text, bcp47Locale: bcp47Locale);
      if (_operationEpoch != epoch) return;
      _stage = PipelineStage.ready;
    } on TextToSpeechException catch (e) {
      if (_operationEpoch != epoch) return;
      _stage = PipelineStage.failed;
      _errorMessage = e.message;
    } finally {
      if (_operationEpoch == epoch) {
        _operationInFlight = false;
      }
      notifyListeners();
    }
  }

  Future<void> replayTurn(ConversationTurn turn) async {
    final text = turn.translatedText;
    if (text == null || text.isEmpty) return;
    await playText(text: text, bcp47Locale: turn.targetBcp47);
  }

  Future<void> cancelCurrentOperation({bool silent = false}) async {
    _operationEpoch++;
    _stopRecordingTimer();
    _operationInFlight = false;
    _activeSpeaker = null;
    _partialTranscript = '';
    await speechService.cancelListening();
    await ttsService.stop();
    await audioSessionService.releaseAudioSession();
    _stage = silent ? PipelineStage.ready : PipelineStage.cancelled;
    if (!silent) {
      _statusMessage = 'Operațiune anulată.';
    }
    notifyListeners();
  }

  void _handleAudioInterruption(AudioInterruptionReason reason) {
    if (!_operationInFlight &&
        _stage != PipelineStage.listening &&
        _stage != PipelineStage.playingAudio) {
      return;
    }
    unawaited(_handleInterruptionAsync(reason));
  }

  Future<void> _handleInterruptionAsync(AudioInterruptionReason reason) async {
    await cancelCurrentOperation(silent: true);
    _statusMessage = reason == AudioInterruptionReason.incomingCall
        ? 'Conversația a fost întreruptă de un apel telefonic.'
        : 'Sesiunea audio a fost întreruptă de sistem. Apăsați din nou pentru a continua.';
    notifyListeners();
  }

  /// Called when app moves to background so microphone/playback stop safely.
  Future<void> handleAppBackgrounded() async {
    if (_operationInFlight ||
        _stage == PipelineStage.listening ||
        _stage == PipelineStage.playingAudio) {
      await cancelCurrentOperation(silent: true);
    }
  }

  /// Prominent privacy control: ends conversation and clears all in-memory transcripts.
  Future<void> endAndClearSession() async {
    await cancelCurrentOperation(silent: true);
    _history.clear();
    _pendingReviewRecognition = null;
    _pendingReviewSpeaker = null;
    _partialTranscript = '';
    _errorMessage = null;
    _statusMessage = 'Sesiune încheiată. Datele conversației au fost șterse.';
    _stage = PipelineStage.ready;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopRecordingTimer();
    _interruptionSub?.cancel();
    audioSessionService.dispose();
    super.dispose();
  }
}
