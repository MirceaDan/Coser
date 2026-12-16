import 'package:material_ui/material_ui.dart';

import '../state/session_controller.dart';
import '../theme/coser_theme.dart';

/// Displays physical phone positioning guidance for emergency department use.
Future<void> showPhonePositioningSheet(
  BuildContext context,
  SessionController controller,
) {
  final audio = controller.audioCapabilities;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: CoserColors.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Row(
                children: <Widget>[
                  Icon(Icons.smartphone, color: CoserColors.emergencyRed),
                  SizedBox(width: 8),
                  Text(
                    'Poziționarea telefonului',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: CoserColors.navy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: CoserColors.backgroundLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: CoserColors.borderSubtle),
                ),
                child: const Column(
                  children: <Widget>[
                    Text(
                      'PACIENT (partea de sus a telefonului)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: CoserColors.teal,
                      ),
                    ),
                    SizedBox(height: 8),
                    Icon(Icons.arrow_upward, color: CoserColors.teal, size: 24),
                    SizedBox(height: 8),
                    Icon(
                      Icons.stay_current_portrait,
                      color: CoserColors.navy,
                      size: 56,
                    ),
                    SizedBox(height: 8),
                    Icon(
                      Icons.arrow_downward,
                      color: CoserColors.emergencyRed,
                      size: 24,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'MEDIC — microfonul principal (partea de jos)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: CoserColors.emergencyRed,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '• Așezați telefonul vertical între medic și pacient, fără a fi nevoie să îl rotiți după fiecare propoziție.\n'
                '• Redarea traducerii folosește difuzorul principal (loudspeaker) pentru inteligibilitate în UPU.\n'
                '• Microfonul telefonului captează ambii vorbitori pe rând (turn-taking) și oprește ascultarea în timpul redării audio pentru a evita ecoul.\n'
                '• Dacă mediul este foarte zgomotos, apropiați telefonul de vorbitorul activ.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: CoserColors.navy,
                ),
              ),
              if (audio != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: CoserColors.tealSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Rută audio activă: ${audio.activeRoute.name} • '
                    'Bluetooth: ${audio.isBluetoothConnected ? "da" : "nu"} • '
                    'Anulare ecou (AEC): ${audio.echoCancellationSupported ? "disponibilă" : "nedetectată"} • '
                    'Reducere zgomot (NS): ${audio.noiseSuppressionSupported ? "disponibilă" : "nedetectată"}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: CoserColors.navy,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Displays medical safety, privacy, and local-vs-cloud transparency info.
Future<void> showPrivacyAndSafetySheet(
  BuildContext context,
  SessionController controller,
) {
  final cap = controller.capability;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: CoserColors.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  ClipOval(
                    child: Image.asset(
                      'assets/images/coser_splash_portrait.png',
                      width: 48,
                      height: 48,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.shield,
                        color: CoserColors.emergencyRed,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Siguranță medicală și confidențialitate',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: CoserColors.navy,
                          ),
                        ),
                        Text(
                          'Coser — inspirat de lingvistul Eugen Coșeriu',
                          style: TextStyle(
                            fontSize: 12,
                            color: CoserColors.navyMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CoserColors.warningSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Avertisment clinic: Coser este un instrument de sprijin pentru comunicare, NU un dispozitiv medical certificat și NU înlocuiește un interpret medical calificat în situații cu risc ridicat (consimțământ chirurgical, alergii critice, dozaje complexe).',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CoserColors.warningAmber,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '• Nu salvează înregistrări audio și nu persistă istoricul conversației după încheierea sesiunii.\n'
                '• Nu solicită acces la cameră, contacte, locație sau scanarea actelor de identitate.\n'
                '• Nu trimite transcrieri către servicii de analiză sau publicitate și nu le scrie în loguri.\n'
                '• Traducere curentă: ${cap?.translationMode.labelRo ?? "Pe dispozitiv (ML Kit)"}.\n'
                '• Recunoaștere vocală: serviciul nativ Android/iOS (poate folosi procesare cloud a sistemului de operare dacă pachetul offline nu este instalat).',
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: CoserColors.navy,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
