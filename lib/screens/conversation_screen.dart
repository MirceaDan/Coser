import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/conversation_turn.dart';
import '../models/language_capability.dart';
import '../services/emergency_phrase_service.dart';
import '../services/patient_localization.dart';
import '../state/session_controller.dart';
import '../theme/coser_theme.dart';
import '../widgets/help_and_privacy_sheets.dart';
import '../widgets/world_map_view.dart';
import 'country_language_screen.dart';
import 'emergency_phrases_screen.dart';

/// Main bidirectional emergency conversation screen.
/// Keeps the world map permanently accessible in 1 tap while providing
/// large, accessible DOCTOR (Romanian) and PACIENT (selected language) panels.
class ConversationScreen extends StatelessWidget {
  const ConversationScreen({
    super.key,
    required this.controller,
    required this.phraseService,
  });

  final SessionController controller;
  final EmergencyPhraseService phraseService;

  void _openPersistentWorldMap(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => CountryLanguageScreen(
          controller: controller,
          isModalOverlay: true,
          onLanguageConfirmed: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  void _openEmergencyPhrases(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EmergencyPhrasesScreen(
          controller: controller,
          phraseService: phraseService,
        ),
      ),
    );
  }

  void _openHistorySheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final turns = controller.history.reversed.toList(growable: false);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Istoric sesiune (doar în memorie)',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: CoserColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Se șterge complet la încheierea sesiunii.',
                    style: TextStyle(
                      fontSize: 12,
                      color: CoserColors.navyMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: turns.isEmpty
                        ? const Center(
                            child: Text(
                              'Nu există replici în această sesiune.',
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            itemCount: turns.length,
                            itemBuilder: (_, idx) {
                              final t = turns[idx];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  title: Text(
                                    '${t.speaker.labelRo} (${t.sourceBcp47} → ${t.targetBcp47})',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: CoserColors.navyMuted,
                                    ),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      const SizedBox(height: 4),
                                      Text(t.originalTranscript),
                                      if (t.translatedText != null) ...<Widget>[
                                        const SizedBox(height: 4),
                                        Text(
                                          t.translatedText!,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: CoserColors.navy,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  trailing: t.translatedText != null
                                      ? IconButton(
                                          tooltip: 'Redă traducerea',
                                          icon: const Icon(
                                            Icons.volume_up,
                                            color: CoserColors.teal,
                                          ),
                                          onPressed: () =>
                                              controller.replayTurn(t),
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmEndSession(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Încheiați conversația?'),
        content: const Text(
          'Toate transcrierile și traducerile din această sesiune vor fi șterse definitiv din memorie.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anulează'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CoserColors.emergencyRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Șterge sesiunea'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.endAndClearSession();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final country = controller.selectedCountry;
        final selLang = controller.selectedLanguage;
        final cap = controller.capability;
        final patientUi = PatientLocalization.forLanguageCode(
          selLang?.language.code ?? 'en',
        );

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/coser_icon.png',
                    width: 28,
                    height: 28,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.local_hospital,
                      color: CoserColors.emergencyRed,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Text('Coser'),
              ],
            ),
            actions: <Widget>[
              IconButton(
                tooltip: 'Poziționarea telefonului',
                icon: const Icon(Icons.smartphone),
                onPressed: () => showPhonePositioningSheet(context, controller),
              ),
              IconButton(
                tooltip: 'Siguranță medicală și confidențialitate',
                icon: const Icon(Icons.shield_outlined),
                onPressed: () => showPrivacyAndSafetySheet(context, controller),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
              children: <Widget>[
                // 1. PERSISTENT WORLD MAP ACCESS BAR (always 1-tap away!)
                _PersistentMapHeader(
                  controller: controller,
                  onTapMap: () => _openPersistentWorldMap(context),
                ),
                const SizedBox(height: 10),

                // Status / error / safety notice banner
                if (controller.errorMessage != null)
                  _AlertBanner(
                    message: controller.errorMessage!,
                    isError: true,
                    actionLabel: controller.permissionPermanentlyDenied
                        ? 'Setări'
                        : controller.hasMissingVoiceAction
                        ? 'Instalează voce'
                        : null,
                    onAction: controller.permissionPermanentlyDenied
                        ? openAppSettings
                        : controller.hasMissingVoiceAction
                        ? () => controller.openTtsVoiceInstall()
                        : null,
                  )
                else if (controller.isDownloadingModels) ...<Widget>[
                  _AlertBanner(
                    message:
                        controller.statusMessage ??
                        'Se descarcă pachetul offline de traducere...',
                    isError: false,
                  ),
                  const SizedBox(height: 6),
                  const LinearProgressIndicator(
                    key: Key('model_download_progress'),
                    color: CoserColors.teal,
                  ),
                ] else if (controller.statusMessage != null)
                  _AlertBanner(
                    message: controller.statusMessage!,
                    isError: false,
                  ),

                // Optional transcript review bar (when reviewBeforeTranslate is enabled)
                if (controller.stage == PipelineStage.reviewingTranscript &&
                    controller.pendingReviewRecognition != null) ...<Widget>[
                  const SizedBox(height: 10),
                  _TranscriptReviewCard(controller: controller),
                ],

                const SizedBox(height: 10),

                // 2. PATIENT PANEL (top — facing patient, localized in patient language)
                _SpeakerPanel(
                  key: const Key('patient_panel'),
                  role: SpeakerRole.patient,
                  headerTitle:
                      '${patientUi.patientTitle} — ${selLang?.language.autonym.toUpperCase() ?? "SELECTAȚI LIMBA"}',
                  headerSubtitle: selLang != null
                      ? '${selLang.language.nameRo} • ${selLang.bcp47}'
                      : 'Alegeți limba de pe hartă',
                  accentColor: CoserColors.teal,
                  softBg: CoserColors.tealSoft,
                  uiStrings: patientUi,
                  controller: controller,
                  latestTurn: controller.latestPatientTurn,
                  enabled: selLang != null && (cap?.canPatientSpeak ?? false),
                  disabledReason: selLang == null
                      ? 'Selectați o limbă de pe hartă.'
                      : !(cap?.translationAvailable ?? false)
                      ? 'Traducerea nu este suportată pentru această limbă.'
                      : !(cap?.asrAvailable ?? false)
                      ? 'Recunoașterea vocală nu este disponibilă pentru ${selLang.displayLabelRo}.'
                      : null,
                ),

                const SizedBox(height: 12),

                // 3. DOCTOR PANEL (bottom — facing physician / primary microphone, always Romanian)
                _SpeakerPanel(
                  key: const Key('doctor_panel'),
                  role: SpeakerRole.doctor,
                  headerTitle: 'DOCTOR — ROMÂNĂ',
                  headerSubtitle: 'ro-RO → ${selLang?.bcp47 ?? "—"}',
                  accentColor: CoserColors.emergencyRed,
                  softBg: CoserColors.emergencyRedSoft,
                  uiStrings: PatientLocalization.forLanguageCode('ro'),
                  controller: controller,
                  latestTurn: controller.latestDoctorTurn,
                  enabled:
                      selLang != null &&
                      (cap?.canDoctorSpeakToPatient ?? false),
                  disabledReason: selLang == null
                      ? 'Selectați o limbă de pe hartă.'
                      : !(cap?.translationAvailable ?? false)
                      ? 'Traducerea pentru ${selLang.displayLabelRo} nu este suportată.'
                      : null,
                ),

                const SizedBox(height: 14),

                // 4. Quick actions: Emergency Phrases, History, Review toggle, End Session
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const Key('emergency_phrases_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CoserColors.navy,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.medical_services_outlined),
                        label: const Text('Fraze urgență'),
                        onPressed: () => _openEmergencyPhrases(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.history),
                        label: Text('Istoric (${controller.history.length})'),
                        onPressed: () => _openHistorySheet(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Toggle: optional cloud generative TTS (only shown when EU proxy is configured)
                if (controller.isCloudTtsConfigured)
                  SwitchListTile(
                    key: const Key('cloud_tts_toggle'),
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text(
                      'Voce AI multilingvă (Gemini TTS — necesită internet)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Trimite doar textul tradus către proxy-ul UE; revine automat la vocea locală offline dacă lipsește conexiunea.',
                      style: TextStyle(fontSize: 11),
                    ),
                    value: controller.isCloudTtsEnabled,
                    onChanged: (v) => controller.setCloudTtsEnabled(v),
                  ),

                // Toggle: review transcript before translating
                SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: const Text(
                    'Verifică transcrierea înainte de traducere',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: controller.reviewBeforeTranslate,
                  onChanged: controller.setReviewBeforeTranslate,
                ),

                // Prominent Privacy Control: End conversation and clear session
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('end_clear_session_btn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CoserColors.emergencyRed,
                      side: const BorderSide(color: CoserColors.emergencyRed),
                    ),
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text('Încheie conversația și șterge sesiunea'),
                    onPressed: () => _confirmEndSession(context),
                  ),
                ),

                const SizedBox(height: 10),
                Text(
                  'Instrument de comunicare pentru UPU — nu înlocuiește un interpret medical calificat în decizii clinice cu risc ridicat.'
                  '${country != null ? " • Țară activă: ${country.nameRo}" : ""}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: CoserColors.navyMuted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PersistentMapHeader extends StatelessWidget {
  const _PersistentMapHeader({
    required this.controller,
    required this.onTapMap,
  });

  final SessionController controller;
  final VoidCallback onTapMap;

  @override
  Widget build(BuildContext context) {
    final country = controller.selectedCountry;
    final selLang = controller.selectedLanguage;
    final cap = controller.capability;

    return InkWell(
      key: const Key('persistent_map_control'),
      borderRadius: BorderRadius.circular(14),
      onTap: onTapMap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: CoserColors.surfaceWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: CoserColors.borderSubtle),
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 96,
              height: 54,
              child: IgnorePointer(
                child: WorldMapView(
                  polygons: controller.countryLanguageService.mapPolygons,
                  countries: controller.countryLanguageService.allCountries,
                  selectedCountryIso2: country?.iso2,
                  onCountrySelected: (_) {},
                  compact: true,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    country != null
                        ? '${country.flag} ${country.nameRo}'
                        : 'Hartă mondială — Selectați țara',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: CoserColors.navy,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    selLang != null
                        ? '${selLang.displayLabelRo} (${selLang.bcp47})'
                        : 'Nicio limbă selectată',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: CoserColors.teal,
                    ),
                  ),
                  if (cap != null)
                    Text(
                      cap.pipelineStatus.labelRo,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color:
                            cap.pipelineStatus ==
                                PipelineSupportStatus.fullSpeechToSpeech
                            ? CoserColors.successGreen
                            : CoserColors.warningAmber,
                      ),
                    ),
                ],
              ),
            ),
            const Column(
              children: <Widget>[
                Icon(Icons.public, color: CoserColors.emergencyRed),
                SizedBox(height: 2),
                Text(
                  'Hartă',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: CoserColors.emergencyRed,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeakerPanel extends StatelessWidget {
  const _SpeakerPanel({
    super.key,
    required this.role,
    required this.headerTitle,
    required this.headerSubtitle,
    required this.accentColor,
    required this.softBg,
    required this.uiStrings,
    required this.controller,
    required this.latestTurn,
    required this.enabled,
    this.disabledReason,
  });

  final SpeakerRole role;
  final String headerTitle;
  final String headerSubtitle;
  final Color accentColor;
  final Color softBg;
  final PatientUiStrings uiStrings;
  final SessionController controller;
  final ConversationTurn? latestTurn;
  final bool enabled;
  final String? disabledReason;

  String _formatElapsed(Duration d) {
    final mins = d.inMinutes;
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String _localizedStageLabel(PipelineStage stage) {
    switch (stage) {
      case PipelineStage.ready:
        return uiStrings.ready;
      case PipelineStage.listening:
        return uiStrings.recording;
      case PipelineStage.processingSpeech:
        return uiStrings.processing;
      case PipelineStage.downloadingModels:
        return stage.labelRo;
      case PipelineStage.translating:
        return uiStrings.translating;
      case PipelineStage.generatingAudio:
        return stage.labelRo;
      case PipelineStage.playingAudio:
        return uiStrings.playing;
      case PipelineStage.cancelled:
        return uiStrings.cancel;
      case PipelineStage.reviewingTranscript:
      case PipelineStage.failed:
      case PipelineStage.unsupported:
        return stage.labelRo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isActiveSpeaker = controller.activeSpeaker == role;
    final isRecording =
        isActiveSpeaker && controller.stage == PipelineStage.listening;
    final isProcessing =
        isActiveSpeaker &&
        (controller.stage == PipelineStage.processingSpeech ||
            controller.stage == PipelineStage.downloadingModels ||
            controller.stage == PipelineStage.translating ||
            controller.stage == PipelineStage.generatingAudio ||
            controller.stage == PipelineStage.playingAudio);
    final isBusyHere = isActiveSpeaker && controller.isBusy;

    final String buttonLabel;
    if (isRecording) {
      buttonLabel = uiStrings.stop;
    } else if (isActiveSpeaker &&
        controller.stage == PipelineStage.processingSpeech) {
      buttonLabel = uiStrings.processing;
    } else if (isActiveSpeaker &&
        controller.stage == PipelineStage.downloadingModels) {
      buttonLabel = 'Descarcă modelul...';
    } else if (isActiveSpeaker &&
        controller.stage == PipelineStage.translating) {
      buttonLabel = uiStrings.translating;
    } else if (isActiveSpeaker &&
        controller.stage == PipelineStage.generatingAudio) {
      buttonLabel = 'Generează vocea...';
    } else if (isActiveSpeaker &&
        controller.stage == PipelineStage.playingAudio) {
      buttonLabel = uiStrings.playing;
    } else {
      buttonLabel = uiStrings.tapToSpeak;
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isRecording
              ? CoserColors.emergencyRed
              : isProcessing
              ? accentColor
              : CoserColors.borderSubtle,
          width: isRecording ? 2.6 : (isProcessing ? 1.8 : 1.0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        headerTitle,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                      Text(
                        headerSubtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: CoserColors.navyMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _StagePill(
                  label: _localizedStageLabel(
                    isActiveSpeaker ? controller.stage : PipelineStage.ready,
                  ),
                  active:
                      isActiveSpeaker &&
                      controller.stage != PipelineStage.ready,
                  accentColor: isRecording
                      ? CoserColors.emergencyRed
                      : accentColor,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Unmistakable live recording indicator bar with elapsed timer
            if (isRecording)
              Container(
                key: Key('recording_indicator_${role.name}'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: CoserColors.emergencyRedSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: CoserColors.emergencyRed,
                    width: 1.4,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.fiber_manual_record,
                          color: CoserColors.emergencyRed,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            uiStrings.recording,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: CoserColors.emergencyRed,
                            ),
                          ),
                        ),
                        Text(
                          _formatElapsed(controller.recordingElapsed),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: CoserColors.navy,
                          ),
                        ),
                      ],
                    ),
                    if (controller.partialTranscript.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        controller.partialTranscript,
                        style: const TextStyle(
                          fontSize: 15,
                          fontStyle: FontStyle.italic,
                          color: CoserColors.navy,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

            // Latest completed turn for this speaker
            if (latestTurn != null) ...<Widget>[
              Text(
                latestTurn!.originalTranscript,
                style: const TextStyle(
                  fontSize: 14,
                  color: CoserColors.navyMuted,
                ),
              ),
              if (latestTurn!.lowConfidenceWarning)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    '⚠ Recunoaștere cu încredere scăzută — verificați sau repetați.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CoserColors.warningAmber,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              if (latestTurn!.translatedText != null)
                Text(
                  latestTurn!.translatedText!,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: CoserColors.navy,
                  ),
                )
              else if (latestTurn!.errorMessage != null)
                Text(
                  latestTurn!.errorMessage!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CoserColors.emergencyRed,
                  ),
                ),
              const SizedBox(height: 10),
            ] else if (disabledReason != null) ...<Widget>[
              Text(
                disabledReason!,
                style: const TextStyle(
                  fontSize: 13,
                  color: CoserColors.warningAmber,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Large accessible primary microphone button (>= 64px height)
            // Explicit tap-to-start / tap-to-stop interaction model.
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: 64,
                    child: ElevatedButton.icon(
                      key: Key('mic_btn_${role.name}'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isRecording
                            ? CoserColors.navy
                            : accentColor,
                        foregroundColor: Colors.white,
                      ),
                      icon: isProcessing
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.6,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              isRecording ? Icons.stop_circle : Icons.mic,
                              size: 28,
                            ),
                      label: Text(
                        buttonLabel,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: !enabled
                          ? null
                          : isRecording
                          ? controller.stopListening
                          : (controller.isBusy &&
                                controller.stage !=
                                    PipelineStage.playingAudio &&
                                controller.stage !=
                                    PipelineStage.generatingAudio
                                ? null
                                : () => controller.startSpeaking(role)),
                    ),
                  ),
                ),
                if (isBusyHere) ...<Widget>[
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 64,
                    child: OutlinedButton(
                      key: Key('cancel_btn_${role.name}'),
                      onPressed: controller.cancelCurrentOperation,
                      child: const Icon(Icons.close),
                    ),
                  ),
                ] else if (latestTurn?.translatedText != null) ...<Widget>[
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 64,
                    child: OutlinedButton.icon(
                      key: Key('replay_btn_${role.name}'),
                      icon: const Icon(Icons.volume_up),
                      label: Text(uiStrings.replay),
                      onPressed: controller.isBusy
                          ? null
                          : () => controller.replayTurn(latestTurn!),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StagePill extends StatelessWidget {
  const _StagePill({
    required this.label,
    required this.active,
    required this.accentColor,
  });

  final String label;
  final bool active;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active
            ? accentColor.withValues(alpha: 0.14)
            : CoserColors.backgroundLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? accentColor : CoserColors.borderSubtle,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: active ? accentColor : CoserColors.navyMuted,
        ),
      ),
    );
  }
}

class _TranscriptReviewCard extends StatelessWidget {
  const _TranscriptReviewCard({required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final rec = controller.pendingReviewRecognition!;
    return Card(
      color: CoserColors.warningSoft,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Verificați transcrierea înainte de traducere:',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: CoserColors.warningAmber,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              rec.transcript,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: CoserColors.navy,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                OutlinedButton(
                  onPressed: controller.discardPendingTranscript,
                  child: const Text('Renunță'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CoserColors.emergencyRed,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.translate),
                    label: const Text('Tradu și redă audio'),
                    onPressed: controller.approvePendingTranscript,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({
    required this.message,
    required this.isError,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isError ? CoserColors.emergencyRedSoft : CoserColors.tealSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            color: isError ? CoserColors.emergencyRed : CoserColors.teal,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isError ? CoserColors.emergencyRed : CoserColors.navy,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
