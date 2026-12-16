import '../models/emergency_phrase.dart';
import 'translation_service.dart';

/// Emergency department clinical phrase library covering all 11 categories.
/// Uses reviewed translations where available and clearly labels auto-translated
/// fallback entries.
class EmergencyPhraseService {
  EmergencyPhraseService({required this.translationService});

  final TranslationService translationService;
  final Map<String, String> _autoTranslationCache = <String, String>{};

  List<EmergencyPhrase> get allPhrases => _phrases;

  List<EmergencyPhrase> phrasesByCategory(PhraseCategory category) {
    return _phrases
        .where((p) => p.category == category)
        .toList(growable: false);
  }

  /// Resolves a phrase for the active language code.
  /// Returns reviewed translation immediately without calling MT; otherwise
  /// falls back to MT and labels it clearly as [TranslationReviewStatus.autoTranslated].
  Future<ResolvedEmergencyPhrase> resolvePhrase(
    EmergencyPhrase phrase,
    String targetLanguageCode,
  ) async {
    final code = targetLanguageCode.toLowerCase();
    if (code == 'ro') {
      return ResolvedEmergencyPhrase(
        phrase: phrase,
        targetLanguageCode: code,
        translatedText: phrase.romanianText,
        reviewStatus: TranslationReviewStatus.reviewed,
      );
    }

    final reviewed = phrase.reviewedTranslations[code];
    if (reviewed != null) {
      return ResolvedEmergencyPhrase(
        phrase: phrase,
        targetLanguageCode: code,
        translatedText: reviewed,
        reviewStatus: TranslationReviewStatus.reviewed,
      );
    }

    final cacheKey = '${phrase.id}:$code';
    final cached = _autoTranslationCache[cacheKey];
    if (cached != null) {
      return ResolvedEmergencyPhrase(
        phrase: phrase,
        targetLanguageCode: code,
        translatedText: cached,
        reviewStatus: TranslationReviewStatus.autoTranslated,
      );
    }

    if (!translationService.supportsLanguagePair('ro', code)) {
      return ResolvedEmergencyPhrase(
        phrase: phrase,
        targetLanguageCode: code,
        translatedText: null,
        reviewStatus: TranslationReviewStatus.unavailable,
      );
    }

    try {
      final result = await translationService.translate(
        text: phrase.romanianText,
        sourceLanguageCode: 'ro',
        targetLanguageCode: code,
      );
      _autoTranslationCache[cacheKey] = result.translatedText;
      return ResolvedEmergencyPhrase(
        phrase: phrase,
        targetLanguageCode: code,
        translatedText: result.translatedText,
        reviewStatus: TranslationReviewStatus.autoTranslated,
      );
    } catch (_) {
      return ResolvedEmergencyPhrase(
        phrase: phrase,
        targetLanguageCode: code,
        translatedText: null,
        reviewStatus: TranslationReviewStatus.unavailable,
      );
    }
  }

  void clearCache() {
    _autoTranslationCache.clear();
  }

  static const List<EmergencyPhrase> _phrases = <EmergencyPhrase>[
    // 1. Pain and location
    EmergencyPhrase(
      id: 'pain_where',
      category: PhraseCategory.painAndLocation,
      romanianText: 'Unde vă doare?',
      reviewedTranslations: <String, String>{
        'en': 'Where does it hurt?',
        'de': 'Wo haben Sie Schmerzen?',
        'es': '¿Dónde le duele?',
        'fr': 'Où avez-vous mal ?',
        'it': 'Dove le fa male?',
        'uk': 'Де у вас болить?',
        'hu': 'Hol fáj?',
        'ar': 'أين تشعر بالألم؟',
      },
    ),
    EmergencyPhrase(
      id: 'pain_point',
      category: PhraseCategory.painAndLocation,
      romanianText: 'Arătați-mi unde vă doare.',
      reviewedTranslations: <String, String>{
        'en': 'Show me where it hurts.',
        'de': 'Zeigen Sie mir, wo es wehtut.',
        'es': 'Muéstreme dónde le duele.',
        'fr': 'Montrez-moi où vous avez mal.',
        'it': 'Mi mostri dove le fa male.',
        'uk': 'Покажіть мені, де болить.',
        'hu': 'Mutassa meg, hol fáj.',
        'ar': 'أرني أين يؤلمك.',
      },
    ),
    EmergencyPhrase(
      id: 'pain_scale',
      category: PhraseCategory.painAndLocation,
      romanianText: 'Cât de puternică este durerea, de la 1 la 10?',
      reviewedTranslations: <String, String>{
        'en': 'How strong is the pain, from 1 to 10?',
        'de': 'Wie stark sind die Schmerzen auf einer Skala von 1 bis 10?',
        'es': '¿Qué tan fuerte es el dolor, del 1 al 10?',
        'fr': 'Quelle est l’intensité de la douleur, de 1 à 10 ?',
        'it': 'Quanto è forte il dolore, da 1 a 10?',
        'uk': 'Наскільки сильний біль від 1 до 10?',
        'hu': 'Mennyire erős a fájdalom 1-től 10-ig?',
        'ar': 'ما مدى شدة الألم من 1 إلى 10؟',
      },
    ),

    // 2. Breathing
    EmergencyPhrase(
      id: 'breath_normal',
      category: PhraseCategory.breathing,
      romanianText: 'Puteți să respirați normal?',
      reviewedTranslations: <String, String>{
        'en': 'Can you breathe normally?',
        'de': 'Können Sie normal atmen?',
        'es': '¿Puede respirar con normalidad?',
        'fr': 'Pouvez-vous respirer normalement ?',
        'it': 'Riesce a respirare normalmente?',
        'uk': 'Ви можете нормально дихати?',
        'hu': 'Tud normálisan lélegezni?',
        'ar': 'هل يمكنك التنفس بشكل طبيعي؟',
      },
    ),
    EmergencyPhrase(
      id: 'breath_chest_pain',
      category: PhraseCategory.breathing,
      romanianText: 'Aveți dureri în piept când respirați?',
      reviewedTranslations: <String, String>{
        'en': 'Do you have chest pain when you breathe?',
        'de': 'Haben Sie beim Atmen Schmerzen in der Brust?',
        'es': '¿Tiene dolor en el pecho al respirar?',
        'fr': 'Avez-vous mal à la poitrine en respirant ?',
        'it': 'Ha dolore al petto quando respira?',
        'uk': 'Чи є у вас біль у грудях під час дихання?',
        'hu': 'Fáj a mellkasa légzés közben?',
        'ar': 'هل تشعر بألم في الصدر عند التنفس؟',
      },
    ),

    // 3. Consciousness
    EmergencyPhrase(
      id: 'conscious_lost',
      category: PhraseCategory.consciousness,
      romanianText: 'Ați pierdut cunoștința?',
      reviewedTranslations: <String, String>{
        'en': 'Did you lose consciousness?',
        'de': 'Haben Sie das Bewusstsein verloren?',
        'es': '¿Perdió el conocimiento?',
        'fr': 'Avez-vous perdu connaissance ?',
        'it': 'Ha perso conoscenza?',
        'uk': 'Ви втрачали свідомість?',
        'hu': 'Elvesztette az eszméletét?',
        'ar': 'هل فقدت الوعي؟',
      },
    ),
    EmergencyPhrase(
      id: 'conscious_dizzy',
      category: PhraseCategory.consciousness,
      romanianText: 'Aveți amețeli sau vedere încețoșată?',
      reviewedTranslations: <String, String>{
        'en': 'Do you feel dizzy or have blurred vision?',
        'de': 'Ist Ihnen schwindelig oder sehen Sie verschwommen?',
        'es': '¿Siente mareos o visión borrosa?',
        'fr': 'Avez-vous des vertiges ou une vision floue ?',
        'it': 'Ha vertigini o vista offuscata?',
        'uk': 'У вас є запаморочення або розмитий зір?',
        'hu': 'Szédül vagy homályosan lát?',
        'ar': 'هل تشعر بدوار أو ضبابية في الرؤية؟',
      },
    ),

    // 4. Allergies
    EmergencyPhrase(
      id: 'allergy_meds',
      category: PhraseCategory.allergies,
      romanianText: 'Aveți alergii la medicamente?',
      reviewedTranslations: <String, String>{
        'en': 'Do you have any medication allergies?',
        'de': 'Haben Sie Allergien gegen Medikamente?',
        'es': '¿Tiene alergia a algún medicamento?',
        'fr': 'Avez-vous des allergies médicamenteuses ?',
        'it': 'Ha allergie a qualche farmaco?',
        'uk': 'Чи є у вас алергія на ліки?',
        'hu': 'Van gyógyszerallergiája?',
        'ar': 'هل لديك حساسية تجاه أي أدوية؟',
      },
    ),

    // 5. Medication
    EmergencyPhrase(
      id: 'meds_current',
      category: PhraseCategory.medication,
      romanianText: 'Ce medicamente luați?',
      reviewedTranslations: <String, String>{
        'en': 'What medications are you taking?',
        'de': 'Welche Medikamente nehmen Sie ein?',
        'es': '¿Qué medicamentos está tomando?',
        'fr': 'Quels médicaments prenez-vous ?',
        'it': 'Quali farmaci sta prendendo?',
        'uk': 'Які ліки ви приймаєте?',
        'hu': 'Milyen gyógyszereket szed?',
        'ar': 'ما هي الأدوية التي تتناولها؟',
      },
    ),

    // 6. Medical history
    EmergencyPhrase(
      id: 'history_chronic',
      category: PhraseCategory.medicalHistory,
      romanianText: 'Aveți boli cronice, cum ar fi diabet sau boli de inimă?',
      reviewedTranslations: <String, String>{
        'en':
            'Do you have chronic conditions such as diabetes or heart disease?',
        'de': 'Haben Sie chronische Erkrankungen wie Diabetes oder Herzkrankheiten?',
        'es':
            '¿Tiene enfermedades crónicas como diabetes o problemas cardíacos?',
        'fr': 'Avez-vous des maladies chroniques comme le diabète ou une maladie cardiaque ?',
        'it': 'Ha malattie croniche come diabete o malattie cardiache?',
        'uk': 'Чи маєте ви хронічні захворювання, такі як діабет або хвороби серця?',
        'hu': 'Van krónikus betegsége, például cukorbetegsége vagy szívbetegsége?',
        'ar': 'هل تعاني من أمراض مزمنة مثل السكري أو أمراض القلب؟',
      },
    ),

    // 7. Injuries
    EmergencyPhrase(
      id: 'injury_head',
      category: PhraseCategory.injuries,
      romanianText: 'V-ați lovit la cap sau la gât?',
      reviewedTranslations: <String, String>{
        'en': 'Did you hit your head or neck?',
        'de': 'Haben Sie sich am Kopf oder am Nacken verletzt?',
        'es': '¿Se golpeó la cabeza o el cuello?',
        'fr': 'Vous êtes-vous cogné la tête ou le cou ?',
        'it': 'Ha battuto la testa o il collo?',
        'uk': 'Ви вдарилися головою або шиєю?',
        'hu': 'Megütötte a fejét vagy a nyakát?',
        'ar': 'هل أصبت في رأسك أو رقبتك؟',
      },
    ),

    // 8. Symptoms and onset
    EmergencyPhrase(
      id: 'symptoms_onset',
      category: PhraseCategory.symptomsAndOnset,
      romanianText: 'De când au început simptomele?',
      reviewedTranslations: <String, String>{
        'en': 'When did the symptoms start?',
        'de': 'Seit wann haben Sie diese Symptome?',
        'es': '¿Cuándo comenzaron los síntomas?',
        'fr': 'Depuis quand avez-vous ces symptômes ?',
        'it': 'Da quando sono iniziati i sintomi?',
        'uk': 'Коли почалися симптоми?',
        'hu': 'Mikor kezdődtek a tünetek?',
        'ar': 'متى بدأت الأعراض؟',
      },
    ),

    // 9. Pregnancy
    EmergencyPhrase(
      id: 'pregnancy_check',
      category: PhraseCategory.pregnancy,
      romanianText: 'Există posibilitatea să fiți însărcinată?',
      reviewedTranslations: <String, String>{
        'en': 'Is there any chance you could be pregnant?',
        'de': 'Besteht die Möglichkeit, dass Sie schwanger sind?',
        'es': '¿Existe la posibilidad de que esté embarazada?',
        'fr': 'Est-il possible que vous soyez enceinte ?',
        'it': 'C’è la possibilità che sia incinta?',
        'uk': 'Чи можливо, що ви вагітні?',
        'hu': 'Fennáll annak a lehetősége, hogy várandós?',
        'ar': 'هل هناك احتمال أن تكوني حاملاً؟',
      },
    ),

    // 10. Consent and procedural instructions
    EmergencyPhrase(
      id: 'consent_exam',
      category: PhraseCategory.consentAndProcedures,
      romanianText: 'Vă voi examina acum. Vă rog să rămâneți nemișcat.',
      reviewedTranslations: <String, String>{
        'en': 'I am going to examine you now. Please stay still.',
        'de':
            'Ich werde Sie jetzt untersuchen. Bitte bleiben Sie ruhig liegen.',
        'es': 'Voy a examinarle ahora. Por favor, quédese quieto.',
        'fr': 'Je vais vous examiner maintenant. Veuillez rester immobile.',
        'it': 'Ora la visiterò. Per favore rimanga fermo.',
        'uk': 'Я зараз вас огляну. Будь ласка, не рухайтеся.',
        'hu': 'Most megvizsgálom. Kérem, maradjon mozdulatlan.',
        'ar': 'سأقوم بفحصك الآن. يرجى البقاء ثابتاً.',
      },
    ),
    EmergencyPhrase(
      id: 'consent_blood_test',
      category: PhraseCategory.consentAndProcedures,
      romanianText: 'Trebuie să vă recoltăm sânge și să vă măsurăm tensiunea.',
      reviewedTranslations: <String, String>{
        'en': 'We need to take a blood sample and check your blood pressure.',
        'de': 'Wir müssen Ihnen Blut abnehmen und Ihren Blutdruck messen.',
        'es': 'Necesitamos tomar una muestra de sangre y medir su presión arterial.',
        'fr': 'Nous devons faire une prise de sang et mesurer votre tension.',
        'it': 'Dobbiamo fare un prelievo di sangue e misurare la pressione.',
        'uk': 'Нам потрібно взяти аналіз крові та виміряти тиск.',
        'hu': 'Vért kell vennünk Öntől és meg kell mérnünk a vérnyomását.',
        'ar': 'نحتاج إلى أخذ عينة دم وقياس ضغط الدم لديك.',
      },
    ),

    // 11. Repetition and confirmation
    EmergencyPhrase(
      id: 'repeat_please',
      category: PhraseCategory.repetitionAndConfirmation,
      romanianText: 'Vă rog să repetați.',
      reviewedTranslations: <String, String>{
        'en': 'Please repeat that.',
        'de': 'Bitte wiederholen Sie das.',
        'es': 'Por favor, repita eso.',
        'fr': 'Veuillez répéter, s’il vous plaît.',
        'it': 'Per favore, ripeta.',
        'uk': 'Будь ласка, повторіть.',
        'hu': 'Kérem, ismételje meg.',
        'ar': 'يرجى التكرار من فضلك.',
      },
    ),
    EmergencyPhrase(
      id: 'confirm_understood',
      category: PhraseCategory.repetitionAndConfirmation,
      romanianText: 'Ați înțeles ce v-am explicat?',
      reviewedTranslations: <String, String>{
        'en': 'Did you understand what I explained?',
        'de': 'Haben Sie verstanden, was ich erklärt habe?',
        'es': '¿Entendió lo que le expliqué?',
        'fr': 'Avez-vous compris ce que je vous ai expliqué ?',
        'it': 'Ha capito quello che le ho spiegato?',
        'uk': 'Ви зрозуміли, що я пояснив?',
        'hu': 'Megértette, amit elmagyaráztam?',
        'ar': 'هل فهمت ما شرحته لك؟',
      },
    ),
  ];
}
