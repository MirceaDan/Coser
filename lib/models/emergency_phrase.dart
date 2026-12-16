/// Emergency clinical phrase library models with explicit reviewed vs auto-translated status.
enum PhraseCategory {
  painAndLocation,
  breathing,
  consciousness,
  allergies,
  medication,
  medicalHistory,
  injuries,
  symptomsAndOnset,
  pregnancy,
  consentAndProcedures,
  repetitionAndConfirmation;

  String get labelRo {
    switch (this) {
      case PhraseCategory.painAndLocation:
        return 'Durere și localizare';
      case PhraseCategory.breathing:
        return 'Respirație';
      case PhraseCategory.consciousness:
        return 'Stare de conștiență';
      case PhraseCategory.allergies:
        return 'Alergii';
      case PhraseCategory.medication:
        return 'Medicație';
      case PhraseCategory.medicalHistory:
        return 'Istoric medical';
      case PhraseCategory.injuries:
        return 'Traumatisme și leziuni';
      case PhraseCategory.symptomsAndOnset:
        return 'Simptome și debut';
      case PhraseCategory.pregnancy:
        return 'Sarcină';
      case PhraseCategory.consentAndProcedures:
        return 'Consimțământ și proceduri';
      case PhraseCategory.repetitionAndConfirmation:
        return 'Repetare și confirmare';
    }
  }
}

enum TranslationReviewStatus {
  reviewed,
  autoTranslated,
  unavailable;

  String get labelRo {
    switch (this) {
      case TranslationReviewStatus.reviewed:
        return 'Traducere revizuită';
      case TranslationReviewStatus.autoTranslated:
        return 'Traducere automată';
      case TranslationReviewStatus.unavailable:
        return 'Indisponibilă';
    }
  }
}

class EmergencyPhrase {
  const EmergencyPhrase({
    required this.id,
    required this.category,
    required this.romanianText,
    required this.reviewedTranslations,
  });

  final String id;
  final PhraseCategory category;
  final String romanianText;

  /// Map of ISO 639-1 language code -> reviewed clinical translation.
  final Map<String, String> reviewedTranslations;
}

class ResolvedEmergencyPhrase {
  const ResolvedEmergencyPhrase({
    required this.phrase,
    required this.targetLanguageCode,
    required this.translatedText,
    required this.reviewStatus,
  });

  final EmergencyPhrase phrase;
  final String targetLanguageCode;
  final String? translatedText;
  final TranslationReviewStatus reviewStatus;
}
