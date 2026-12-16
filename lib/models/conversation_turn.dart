/// Models for bidirectional doctor-patient conversation turns and pipeline states.
enum SpeakerRole {
  doctor,
  patient;

  String get labelRo => this == SpeakerRole.doctor ? 'DOCTOR' : 'PACIENT';
}

enum PipelineStage {
  ready,
  listening,
  processingSpeech,
  reviewingTranscript,
  downloadingModels,
  translating,
  generatingAudio,
  playingAudio,
  failed,
  unsupported,
  cancelled;

  String get labelRo {
    switch (this) {
      case PipelineStage.ready:
        return 'Pregătit';
      case PipelineStage.listening:
        return 'Ascultă...';
      case PipelineStage.processingSpeech:
        return 'Procesează vocea...';
      case PipelineStage.reviewingTranscript:
        return 'Verificați transcrierea';
      case PipelineStage.downloadingModels:
        return 'Descarcă modelul offline...';
      case PipelineStage.translating:
        return 'Traduce...';
      case PipelineStage.generatingAudio:
        return 'Generează vocea...';
      case PipelineStage.playingAudio:
        return 'Redă traducerea...';
      case PipelineStage.failed:
        return 'Eroare';
      case PipelineStage.unsupported:
        return 'Nesuportat';
      case PipelineStage.cancelled:
        return 'Anulat';
    }
  }
}

class RecognitionResult {
  const RecognitionResult({
    required this.transcript,
    required this.bcp47,
    this.confidence,
    this.lowConfidenceWarning = false,
  });

  final String transcript;
  final String bcp47;

  /// Null when the ASR provider does not supply a reliable confidence score.
  /// Coser never fabricates confidence values.
  final double? confidence;
  final bool lowConfidenceWarning;
}

class TranslationResult {
  const TranslationResult({
    required this.sourceText,
    required this.translatedText,
    required this.sourceLanguageCode,
    required this.targetLanguageCode,
    required this.providerName,
    required this.isOnDevice,
  });

  final String sourceText;
  final String translatedText;
  final String sourceLanguageCode;
  final String targetLanguageCode;
  final String providerName;
  final bool isOnDevice;
}

class ConversationTurn {
  const ConversationTurn({
    required this.id,
    required this.speaker,
    required this.sourceLanguageCode,
    required this.sourceBcp47,
    required this.targetLanguageCode,
    required this.targetBcp47,
    required this.originalTranscript,
    required this.translatedText,
    required this.timestamp,
    this.confidence,
    this.lowConfidenceWarning = false,
    this.translationProvider,
    this.isOnDeviceTranslation = true,
    this.errorMessage,
    this.ttsPlayed = false,
  });

  final String id;
  final SpeakerRole speaker;
  final String sourceLanguageCode;
  final String sourceBcp47;
  final String targetLanguageCode;
  final String targetBcp47;
  final String originalTranscript;
  final String? translatedText;
  final DateTime timestamp;
  final double? confidence;
  final bool lowConfidenceWarning;
  final String? translationProvider;
  final bool isOnDeviceTranslation;
  final String? errorMessage;
  final bool ttsPlayed;

  ConversationTurn copyWith({
    String? translatedText,
    String? translationProvider,
    bool? isOnDeviceTranslation,
    String? errorMessage,
    bool? ttsPlayed,
  }) {
    return ConversationTurn(
      id: id,
      speaker: speaker,
      sourceLanguageCode: sourceLanguageCode,
      sourceBcp47: sourceBcp47,
      targetLanguageCode: targetLanguageCode,
      targetBcp47: targetBcp47,
      originalTranscript: originalTranscript,
      translatedText: translatedText ?? this.translatedText,
      timestamp: timestamp,
      confidence: confidence,
      lowConfidenceWarning: lowConfidenceWarning,
      translationProvider: translationProvider ?? this.translationProvider,
      isOnDeviceTranslation:
          isOnDeviceTranslation ?? this.isOnDeviceTranslation,
      errorMessage: errorMessage,
      ttsPlayed: ttsPlayed ?? this.ttsPlayed,
    );
  }
}
