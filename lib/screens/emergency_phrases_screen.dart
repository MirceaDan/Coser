import 'package:material_ui/material_ui.dart';

import '../models/emergency_phrase.dart';
import '../services/emergency_phrase_service.dart';
import '../state/session_controller.dart';
import '../theme/coser_theme.dart';

/// Emergency phrase library covering all 11 clinical categories.
/// Follows the authoritative selected language in [SessionController] and
/// clearly distinguishes reviewed vs auto-translated phrases.
class EmergencyPhrasesScreen extends StatefulWidget {
  const EmergencyPhrasesScreen({
    super.key,
    required this.controller,
    required this.phraseService,
  });

  final SessionController controller;
  final EmergencyPhraseService phraseService;

  @override
  State<EmergencyPhrasesScreen> createState() => _EmergencyPhrasesScreenState();
}

class _EmergencyPhrasesScreenState extends State<EmergencyPhrasesScreen> {
  PhraseCategory _selectedCategory = PhraseCategory.painAndLocation;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final selectedLang = widget.controller.selectedLanguage;
        final targetCode = selectedLang?.language.code ?? 'en';
        final targetBcp47 = selectedLang?.bcp47 ?? 'en-US';
        final phrases = widget.phraseService.phrasesByCategory(
          _selectedCategory,
        );

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Fraze de urgență'),
                Text(
                  selectedLang != null
                      ? 'Română → ${selectedLang.displayLabelRo} ($targetBcp47)'
                      : 'Nicio limbă selectată',
                  style: const TextStyle(
                    fontSize: 12,
                    color: CoserColors.navyMuted,
                  ),
                ),
              ],
            ),
          ),
          body: Column(
            children: <Widget>[
              SizedBox(
                height: 54,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  children: PhraseCategory.values
                      .map((category) {
                        final selected = category == _selectedCategory;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(category.labelRo),
                            selected: selected,
                            selectedColor: CoserColors.emergencyRedSoft,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = category),
                          ),
                        );
                      })
                      .toList(growable: false),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: phrases.length,
                  itemBuilder: (context, index) {
                    final phrase = phrases[index];
                    return FutureBuilder<ResolvedEmergencyPhrase>(
                      key: ValueKey('${phrase.id}_$targetCode'),
                      future: widget.phraseService.resolvePhrase(
                        phrase,
                        targetCode,
                      ),
                      builder: (context, snapshot) {
                        final resolved = snapshot.data;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  phrase.romanianText,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: CoserColors.navyMuted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting)
                                  const LinearProgressIndicator()
                                else if (resolved?.translatedText != null)
                                  Text(
                                    resolved!.translatedText!,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: CoserColors.navy,
                                    ),
                                  )
                                else
                                  const Text(
                                    'Traducerea nu este disponibilă pentru această limbă.',
                                    style: TextStyle(
                                      color: CoserColors.emergencyRed,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                const SizedBox(height: 12),
                                Row(
                                  children: <Widget>[
                                    if (resolved != null)
                                      _ReviewStatusChip(
                                        status: resolved.reviewStatus,
                                      ),
                                    const Spacer(),
                                    if (resolved?.translatedText != null)
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: CoserColors.teal,
                                          foregroundColor: Colors.white,
                                        ),
                                        icon: const Icon(Icons.volume_up),
                                        label: const Text('Redă audio'),
                                        onPressed: () {
                                          widget.controller.playText(
                                            text: resolved!.translatedText!,
                                            bcp47Locale: targetBcp47,
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReviewStatusChip extends StatelessWidget {
  const _ReviewStatusChip({required this.status});

  final TranslationReviewStatus status;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    switch (status) {
      case TranslationReviewStatus.reviewed:
        bg = CoserColors.successSoft;
        fg = CoserColors.successGreen;
      case TranslationReviewStatus.autoTranslated:
        bg = CoserColors.warningSoft;
        fg = CoserColors.warningAmber;
      case TranslationReviewStatus.unavailable:
        bg = CoserColors.emergencyRedSoft;
        fg = CoserColors.emergencyRed;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.labelRo,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
