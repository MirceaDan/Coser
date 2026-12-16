/// Localized patient-facing UI labels so the patient can understand basic
/// controls and confirm their language without reading Romanian.
class PatientUiStrings {
  const PatientUiStrings({
    required this.patientTitle,
    required this.tapToSpeak,
    required this.listening,
    required this.stop,
    required this.replay,
    required this.doYouSpeakThisLanguage,
  });

  final String patientTitle;
  final String tapToSpeak;
  final String listening;
  final String stop;
  final String replay;
  final String doYouSpeakThisLanguage;
}

class PatientLocalization {
  static const PatientUiStrings _fallback = PatientUiStrings(
    patientTitle: 'PATIENT',
    tapToSpeak: 'Tap to speak',
    listening: 'Listening...',
    stop: 'Stop',
    replay: 'Replay',
    doYouSpeakThisLanguage: 'Do you speak this language?',
  );

  static const Map<String, PatientUiStrings> _strings =
      <String, PatientUiStrings>{
        'ro': PatientUiStrings(
          patientTitle: 'PACIENT',
          tapToSpeak: 'Apăsați pentru a vorbi',
          listening: 'Ascultă...',
          stop: 'Opriți',
          replay: 'Redă din nou',
          doYouSpeakThisLanguage: 'Vorbiți limba română?',
        ),
        'en': PatientUiStrings(
          patientTitle: 'PATIENT',
          tapToSpeak: 'Tap to speak',
          listening: 'Listening...',
          stop: 'Stop',
          replay: 'Replay',
          doYouSpeakThisLanguage: 'Do you speak English?',
        ),
        'de': PatientUiStrings(
          patientTitle: 'PATIENT',
          tapToSpeak: 'Tippen zum Sprechen',
          listening: 'Hört zu...',
          stop: 'Stopp',
          replay: 'Wiederholen',
          doYouSpeakThisLanguage: 'Sprechen Sie Deutsch?',
        ),
        'es': PatientUiStrings(
          patientTitle: 'PACIENTE',
          tapToSpeak: 'Toque para hablar',
          listening: 'Escuchando...',
          stop: 'Detener',
          replay: 'Repetir',
          doYouSpeakThisLanguage: '¿Habla español?',
        ),
        'fr': PatientUiStrings(
          patientTitle: 'PATIENT',
          tapToSpeak: 'Appuyez pour parler',
          listening: 'Écoute...',
          stop: 'Arrêter',
          replay: 'Réécouter',
          doYouSpeakThisLanguage: 'Parlez-vous français ?',
        ),
        'it': PatientUiStrings(
          patientTitle: 'PAZIENTE',
          tapToSpeak: 'Tocca per parlare',
          listening: 'Ascolto...',
          stop: 'Ferma',
          replay: 'Riascolta',
          doYouSpeakThisLanguage: 'Parla italiano?',
        ),
        'uk': PatientUiStrings(
          patientTitle: 'ПАЦІЄНТ',
          tapToSpeak: 'Натисніть, щоб говорити',
          listening: 'Слухаю...',
          stop: 'Зупинити',
          replay: 'Повторити',
          doYouSpeakThisLanguage: 'Ви розмовляєте українською?',
        ),
        'hu': PatientUiStrings(
          patientTitle: 'BETEG',
          tapToSpeak: 'Érintse meg a beszédhez',
          listening: 'Hallgat...',
          stop: 'Leállítás',
          replay: 'Újrajátszás',
          doYouSpeakThisLanguage: 'Beszél magyarul?',
        ),
        'ar': PatientUiStrings(
          patientTitle: 'المريض',
          tapToSpeak: 'اضغط للتحدث',
          listening: 'جارٍ الاستماع...',
          stop: 'إيقاف',
          replay: 'إعادة التشغيل',
          doYouSpeakThisLanguage: 'هل تتحدث العربية؟',
        ),
        'ru': PatientUiStrings(
          patientTitle: 'ПАЦИЕНТ',
          tapToSpeak: 'Нажмите, чтобы говорить',
          listening: 'Слушаю...',
          stop: 'Стоп',
          replay: 'Повторить',
          doYouSpeakThisLanguage: 'Вы говорите по-русски?',
        ),
        'tr': PatientUiStrings(
          patientTitle: 'HASTA',
          tapToSpeak: 'Konuşmak için dokunun',
          listening: 'Dinleniyor...',
          stop: 'Durdur',
          replay: 'Tekrar dinle',
          doYouSpeakThisLanguage: 'Türkçe konuşuyor musunuz?',
        ),
        'pl': PatientUiStrings(
          patientTitle: 'PACJENT',
          tapToSpeak: 'Dotknij, aby mówić',
          listening: 'Słucham...',
          stop: 'Zatrzymaj',
          replay: 'Odtwórz ponownie',
          doYouSpeakThisLanguage: 'Czy mówi Pan/Pani po polsku?',
        ),
        'pt': PatientUiStrings(
          patientTitle: 'PACIENTE',
          tapToSpeak: 'Toque para falar',
          listening: 'Ouvindo...',
          stop: 'Parar',
          replay: 'Repetir',
          doYouSpeakThisLanguage: 'Fala português?',
        ),
        'nl': PatientUiStrings(
          patientTitle: 'PATIËNT',
          tapToSpeak: 'Tik om te spreken',
          listening: 'Luisteren...',
          stop: 'Stop',
          replay: 'Opnieuw afspelen',
          doYouSpeakThisLanguage: 'Spreekt u Nederlands?',
        ),
        'zh': PatientUiStrings(
          patientTitle: '患者',
          tapToSpeak: '点击说话',
          listening: '正在聆听...',
          stop: '停止',
          replay: '重播',
          doYouSpeakThisLanguage: '您说中文吗？',
        ),
        'ja': PatientUiStrings(
          patientTitle: '患者',
          tapToSpeak: 'タップして話す',
          listening: '聞き取り中...',
          stop: '停止',
          replay: '再生',
          doYouSpeakThisLanguage: '日本語を話せますか？',
        ),
        'ko': PatientUiStrings(
          patientTitle: '환자',
          tapToSpeak: '말하려면 탭하세요',
          listening: '듣는 중...',
          stop: '중지',
          replay: '다시 듣기',
          doYouSpeakThisLanguage: '한국어를 하시나요?',
        ),
        'hi': PatientUiStrings(
          patientTitle: 'रोगी',
          tapToSpeak: 'बोलने के लिए टैप करें',
          listening: 'सुन रहा है...',
          stop: 'रोकें',
          replay: 'फिर से सुनें',
          doYouSpeakThisLanguage: 'क्या आप हिंदी बोलते हैं?',
        ),
        'bg': PatientUiStrings(
          patientTitle: 'ПАЦИЕНТ',
          tapToSpeak: 'Докоснете, за да говорите',
          listening: 'Слуша...',
          stop: 'Стоп',
          replay: 'Повтори',
          doYouSpeakThisLanguage: 'Говорите ли български?',
        ),
        'sr': PatientUiStrings(
          patientTitle: 'ПАЦИЈЕНТ',
          tapToSpeak: 'Додирните да говорите',
          listening: 'Слушам...',
          stop: 'Стоп',
          replay: 'Понови',
          doYouSpeakThisLanguage: 'Да ли говорите српски?',
        ),
        'el': PatientUiStrings(
          patientTitle: 'ΑΣΘΕΝΗΣ',
          tapToSpeak: 'Πατήστε για να μιλήσετε',
          listening: 'Ακούω...',
          stop: 'Διακοπή',
          replay: 'Επανάληψη',
          doYouSpeakThisLanguage: 'Μιλάτε ελληνικά;',
        ),
        'ca': PatientUiStrings(
          patientTitle: 'PACIENT',
          tapToSpeak: 'Toqueu per parlar',
          listening: 'Escoltant...',
          stop: 'Atura',
          replay: 'Repeteix',
          doYouSpeakThisLanguage: 'Parleu català?',
        ),
        'eu': PatientUiStrings(
          patientTitle: 'PAZIENTEA',
          tapToSpeak: 'Sakatu hitz egiteko',
          listening: 'Entzuten...',
          stop: 'Gelditu',
          replay: 'Errepikatu',
          doYouSpeakThisLanguage: 'Euskaraz hitz egiten duzu?',
        ),
        'gl': PatientUiStrings(
          patientTitle: 'PACIENTE',
          tapToSpeak: 'Toca para falar',
          listening: 'Escoitando...',
          stop: 'Deter',
          replay: 'Repetir',
          doYouSpeakThisLanguage: 'Fala galego?',
        ),
        'rm': PatientUiStrings(
          patientTitle: 'PAZIENT',
          tapToSpeak: 'Tutgar per discurrer',
          listening: 'Taedla...',
          stop: 'Stop',
          replay: 'Repeter',
          doYouSpeakThisLanguage: 'Discurris Vus rumantsch?',
        ),
      };

  static PatientUiStrings forLanguageCode(String code) {
    return _strings[code.toLowerCase()] ?? _fallback;
  }
}
