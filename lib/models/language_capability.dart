/// Language capability registry models recording per-language and per-provider
/// speech recognition, translation, and speech synthesis support.
enum ProcessingMode {
  onDevice,
  cloud,
  hybrid,
  unavailable;

  String get labelRo {
    switch (this) {
      case ProcessingMode.onDevice:
        return 'Pe dispozitiv (local)';
      case ProcessingMode.cloud:
        return 'Cloud (server configurat)';
      case ProcessingMode.hybrid:
        return 'Hibrid (local + cloud)';
      case ProcessingMode.unavailable:
        return 'Indisponibil';
    }
  }
}

enum TestedStatus {
  verifiedOnDevice,
  verifiedAutomated,
  untested;

  String get labelRo {
    switch (this) {
      case TestedStatus.verifiedOnDevice:
        return 'Verificat pe dispozitiv';
      case TestedStatus.verifiedAutomated:
        return 'Verificat automat (pipeline)';
      case TestedStatus.untested:
        return 'Netestat pe dispozitiv fizic';
    }
  }
}

enum PipelineSupportStatus {
  /// Full bidirectional ASR + MT + TTS is available.
  fullSpeechToSpeech,

  /// Translation works, but ASR or TTS is missing (e.g. text-only or one-way speech).
  partialTextOrOneWay,

  /// Translation itself is unavailable for this language.
  unsupported;

  String get labelRo {
    switch (this) {
      case PipelineSupportStatus.fullSpeechToSpeech:
        return 'Suport complet voce-la-voce';
      case PipelineSupportStatus.partialTextOrOneWay:
        return 'Suport parțial (doar text / fără voce completă)';
      case PipelineSupportStatus.unsupported:
        return 'Limbă nesuportată pentru traducere automată';
    }
  }
}

class LanguageCapability {
  const LanguageCapability({
    required this.languageCode,
    required this.bcp47,
    required this.countryCodes,
    required this.asrAvailable,
    required this.translationAvailable,
    required this.ttsAvailable,
    required this.asrMode,
    required this.translationMode,
    required this.ttsMode,
    required this.regionalVariants,
    required this.requiredLanguagePacks,
    required this.testedStatus,
    this.knownLimitations = const <String>[],
  });

  final String languageCode;
  final String bcp47;
  final List<String> countryCodes;
  final bool asrAvailable;
  final bool translationAvailable;
  final bool ttsAvailable;
  final ProcessingMode asrMode;
  final ProcessingMode translationMode;
  final ProcessingMode ttsMode;
  final List<String> regionalVariants;
  final List<String> requiredLanguagePacks;
  final TestedStatus testedStatus;
  final List<String> knownLimitations;

  PipelineSupportStatus get pipelineStatus {
    if (!translationAvailable) {
      return PipelineSupportStatus.unsupported;
    }
    if (asrAvailable && ttsAvailable) {
      return PipelineSupportStatus.fullSpeechToSpeech;
    }
    return PipelineSupportStatus.partialTextOrOneWay;
  }

  bool get canDoctorSpeakToPatient => translationAvailable;
  bool get canPlayPatientAudio => translationAvailable && ttsAvailable;
  bool get canPatientSpeak => translationAvailable && asrAvailable;
}
