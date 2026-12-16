import 'package:material_ui/material_ui.dart';

import '../models/country_language.dart';
import '../models/language_capability.dart';
import '../services/patient_localization.dart';
import '../state/session_controller.dart';
import '../theme/coser_theme.dart';
import '../widgets/world_map_view.dart';

/// World map and country/language selection interface.
/// Accessible immediately on launch AND persistently during any active conversation.
class CountryLanguageScreen extends StatefulWidget {
  const CountryLanguageScreen({
    super.key,
    required this.controller,
    required this.onLanguageConfirmed,
    this.isModalOverlay = false,
  });

  final SessionController controller;
  final VoidCallback onLanguageConfirmed;
  final bool isModalOverlay;

  @override
  State<CountryLanguageScreen> createState() => _CountryLanguageScreenState();
}

class _CountryLanguageScreenState extends State<CountryLanguageScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _searchByLanguage = false;
  String _query = '';
  CountryRecord? _previewCountry;

  @override
  void initState() {
    super.initState();
    _previewCountry = widget.controller.selectedCountry;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onCountryTapped(CountryRecord country) {
    setState(() {
      _previewCountry = country;
      _searchByLanguage = false;
    });
    // Does not silently switch the active patient language until confirmed.
    widget.controller.selectCountry(country);
  }

  Future<void> _confirmLanguageSelection(
    LanguageRecord language, {
    String? bcp47Override,
    String? variantLabelRo,
  }) async {
    final confirmed = await _showPatientConfirmationDialog(
      language: language,
      bcp47: bcp47Override ?? language.defaultBcp47,
      variantLabelRo: variantLabelRo,
    );
    if (!confirmed || !mounted) return;

    await widget.controller.selectPatientLanguage(
      language: language,
      bcp47Override: bcp47Override,
      variantLabelRo: variantLabelRo,
      associatedCountry: _previewCountry,
      confirmedByPhysician: true,
    );
    widget.onLanguageConfirmed();
  }

  Future<bool> _showPatientConfirmationDialog({
    required LanguageRecord language,
    required String bcp47,
    String? variantLabelRo,
  }) async {
    final cap = widget.controller.capabilityService.assessLanguage(
      language,
      bcp47Override: bcp47,
      cloudTranslationConfigured: widget.controller.cloudTranslationConfigured,
    );
    final patientStrings = PatientLocalization.forLanguageCode(language.code);

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Row(
            children: <Widget>[
              const Icon(Icons.verified_user, color: CoserColors.teal),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Confirmați limba pacientului',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: CoserColors.navy,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: CoserColors.tealSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CoserColors.teal.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        language.autonym,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: CoserColors.navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        patientStrings.doYouSpeakThisLanguage,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: CoserColors.teal,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${variantLabelRo ?? language.nameRo} ($bcp47)',
                        style: const TextStyle(
                          fontSize: 13,
                          color: CoserColors.navyMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _CapabilityBadge(capability: cap),
                if (cap.knownLimitations.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  for (final lim in cap.knownLimitations)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• $lim',
                        style: const TextStyle(
                          fontSize: 12,
                          color: CoserColors.navyMuted,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'Arătați acest mesaj pacientului pentru a confirma că înțelege limba selectată. Nu presupuneți limba doar din țară.',
                  style: TextStyle(fontSize: 12, color: CoserColors.navyMuted),
                ),
              ],
            ),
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
              child: const Text('Confirmă limba'),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final clService = widget.controller.countryLanguageService;
    final filteredCountries = _searchByLanguage
        ? const <CountryRecord>[]
        : clService.searchCountries(_query);
    final filteredLanguages = _searchByLanguage
        ? clService.searchLanguages(_query)
        : const <LanguageRecord>[];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/coser_icon.png',
                width: 30,
                height: 30,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.public, color: CoserColors.emergencyRed),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Coser — Selectare țară și limbă'),
                  Text(
                    'Every voice deserves to be understood.',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: CoserColors.navyMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (widget.isModalOverlay)
            IconButton(
              tooltip: 'Înapoi la conversație',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            // Interactive Vector World Map (always 1-tap selectable)
            WorldMapView(
              polygons: clService.mapPolygons,
              countries: clService.allCountries,
              selectedCountryIso2: _previewCountry?.iso2,
              onCountrySelected: _onCountryTapped,
            ),
            const SizedBox(height: 12),

            // Mode switcher: Country search vs independent Language search / override
            Row(
              children: <Widget>[
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Caută țară (257)')),
                    selected: !_searchByLanguage,
                    onSelected: (_) =>
                        setState(() => _searchByLanguage = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Caută limbă direct')),
                    selected: _searchByLanguage,
                    onSelected: (_) => setState(() => _searchByLanguage = true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: _searchByLanguage
                    ? 'Căutați orice limbă (ex: Germană, Catalan, العربية)...'
                    : 'Căutați orice țară sau cod ISO (ex: Elveția, DE, ES)...',
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 12),

            // Selected country -> mapped languages panel
            if (!_searchByLanguage && _previewCountry != null)
              _CountryLanguagesCard(
                country: _previewCountry!,
                controller: widget.controller,
                onSelectLanguage: (lang, bcp47, label) =>
                    _confirmLanguageSelection(
                      lang,
                      bcp47Override: bcp47,
                      variantLabelRo: label,
                    ),
                onManualOverride: () =>
                    setState(() => _searchByLanguage = true),
              ),

            const SizedBox(height: 12),

            // Search results list
            if (_searchByLanguage) ...<Widget>[
              Text(
                'Limbi disponibile (${filteredLanguages.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: CoserColors.navy,
                ),
              ),
              const SizedBox(height: 8),
              for (final lang in filteredLanguages.take(60))
                _LanguageTile(
                  language: lang,
                  controller: widget.controller,
                  onTap: (bcp47, label) => _confirmLanguageSelection(
                    lang,
                    bcp47Override: bcp47,
                    variantLabelRo: label,
                  ),
                ),
            ] else ...<Widget>[
              Text(
                _query.isEmpty
                    ? 'Selectați o țară de pe hartă sau din listă (${filteredCountries.length})'
                    : 'Rezultate țări (${filteredCountries.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: CoserColors.navy,
                ),
              ),
              const SizedBox(height: 8),
              for (final country in filteredCountries.take(60))
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    leading: Text(
                      country.flag.isNotEmpty ? country.flag : country.iso2,
                      style: const TextStyle(fontSize: 24),
                    ),
                    title: Text(
                      country.nameRo,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text('${country.nameEn} • ${country.iso2}'),
                    trailing: _previewCountry?.iso2 == country.iso2
                        ? const Icon(
                            Icons.check_circle,
                            color: CoserColors.emergencyRed,
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () => _onCountryTapped(country),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountryLanguagesCard extends StatelessWidget {
  const _CountryLanguagesCard({
    required this.country,
    required this.controller,
    required this.onSelectLanguage,
    required this.onManualOverride,
  });

  final CountryRecord country;
  final SessionController controller;
  final void Function(LanguageRecord, String?, String?) onSelectLanguage;
  final VoidCallback onManualOverride;

  @override
  Widget build(BuildContext context) {
    final clService = controller.countryLanguageService;
    return Card(
      color: CoserColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: CoserColors.emergencyRed, width: 1.4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  country.flag.isNotEmpty ? country.flag : country.iso2,
                  style: const TextStyle(fontSize: 28),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        country.nameRo,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: CoserColors.navy,
                        ),
                      ),
                      Text(
                        '${country.nameEn} (${country.iso2})',
                        style: const TextStyle(
                          fontSize: 13,
                          color: CoserColors.navyMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Limbi asociate (CLDR) — confirmați limba vorbită de pacient:',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CoserColors.navy,
              ),
            ),
            const SizedBox(height: 8),
            for (final assoc in country.languages)
              Builder(
                builder: (context) {
                  final lang = clService.findLanguageByCode(assoc.languageCode);
                  if (lang == null) return const SizedBox.shrink();
                  return _LanguageTile(
                    language: lang,
                    statusLabel: assoc.status.labelRo,
                    controller: controller,
                    onTap: (bcp47, label) =>
                        onSelectLanguage(lang, bcp47, label),
                  );
                },
              ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.translate, size: 18),
                label: const Text('Altă limbă (selectare manuală)'),
                onPressed: onManualOverride,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.language,
    required this.controller,
    required this.onTap,
    this.statusLabel,
  });

  final LanguageRecord language;
  final SessionController controller;
  final void Function(String? bcp47, String? variantLabelRo) onTap;
  final String? statusLabel;

  @override
  Widget build(BuildContext context) {
    final cap = controller.capabilityService.assessLanguage(
      language,
      cloudTranslationConfigured: controller.cloudTranslationConfigured,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onTap(language.defaultBcp47, null),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${language.nameRo} • ${language.autonym}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: CoserColors.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusLabel != null
                              ? '${language.nameEn} • $statusLabel • ${language.defaultBcp47}'
                              : '${language.nameEn} • ${language.defaultBcp47}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: CoserColors.navyMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios,
                    size: 16,
                    color: CoserColors.navyMuted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _CapabilityBadge(capability: cap),
            if (language.variants.length > 1) ...<Widget>[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: language.variants
                    .map(
                      (v) => ActionChip(
                        label: Text(
                          '${v.labelRo} (${v.bcp47})',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () => onTap(v.bcp47, v.labelRo),
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CapabilityBadge extends StatelessWidget {
  const _CapabilityBadge({required this.capability});

  final LanguageCapability capability;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;

    switch (capability.pipelineStatus) {
      case PipelineSupportStatus.fullSpeechToSpeech:
        bg = CoserColors.successSoft;
        fg = CoserColors.successGreen;
        icon = Icons.record_voice_over;
      case PipelineSupportStatus.partialTextOrOneWay:
        bg = CoserColors.warningSoft;
        fg = CoserColors.warningAmber;
        icon = Icons.text_fields;
      case PipelineSupportStatus.unsupported:
        bg = CoserColors.emergencyRedSoft;
        fg = CoserColors.emergencyRed;
        icon = Icons.block;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              capability.pipelineStatus.labelRo,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
