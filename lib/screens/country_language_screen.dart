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

  Future<void> _selectLanguageDirectly(LanguageRecord language) async {
    await widget.controller.selectPatientLanguage(
      language: language,
      associatedCountry: _previewCountry,
      confirmedByPhysician: true,
    );
    if (!mounted) return;
    widget.onLanguageConfirmed();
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

            // Selected country -> mapped official languages panel
            if (!_searchByLanguage && _previewCountry != null)
              _CountryLanguagesCard(
                country: _previewCountry!,
                controller: widget.controller,
                onSelectLanguage: _selectLanguageDirectly,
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
                  onTap: () => _selectLanguageDirectly(lang),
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
  final void Function(LanguageRecord language) onSelectLanguage;
  final VoidCallback onManualOverride;

  @override
  Widget build(BuildContext context) {
    final clService = controller.countryLanguageService;
    final officialLanguages = country.primaryOfficialLanguages;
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
            Text(
              officialLanguages.length == 1
                  ? 'Limbă oficială — apăsați pentru a începe:'
                  : 'Limbi oficiale — selectați limba pacientului:',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CoserColors.navy,
              ),
            ),
            const SizedBox(height: 8),
            for (final assoc in officialLanguages)
              Builder(
                builder: (context) {
                  final lang = clService.findLanguageByCode(assoc.languageCode);
                  if (lang == null) return const SizedBox.shrink();
                  return _LanguageTile(
                    language: lang,
                    country: country,
                    statusLabel: assoc.status.labelRo,
                    controller: controller,
                    onTap: () => onSelectLanguage(lang),
                  );
                },
              ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.translate, size: 18),
                label: const Text('Altă limbă (căutare manuală)'),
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
    this.country,
    this.statusLabel,
  });

  final LanguageRecord language;
  final CountryRecord? country;
  final SessionController controller;
  final VoidCallback onTap;
  final String? statusLabel;

  @override
  Widget build(BuildContext context) {
    final autoLocale = controller.capabilityService.resolveBestLocale(
      language,
      country: country,
    );
    final cap = controller.capabilityService.assessLanguage(
      language,
      bcp47Override: autoLocale,
      cloudTranslationConfigured: controller.cloudTranslationConfigured,
    );
    final patientPrompt = PatientLocalization.forLanguageCode(
      language.code,
    ).doYouSpeakThisLanguage;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        key: Key('lang_tile_${language.code}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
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
                          '${language.nameRo} • ${language.autonym}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: CoserColors.navy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          patientPrompt,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CoserColors.teal,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusLabel != null
                              ? '${language.nameEn} • $statusLabel'
                              : language.nameEn,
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
              const SizedBox(height: 8),
              _CapabilityBadge(capability: cap),
            ],
          ),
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
