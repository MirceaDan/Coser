# Coser — Universal Emergency Voice Translator

**Every voice deserves to be understood.**

Coser is a cross-platform Flutter mobile application designed to help Romanian-speaking emergency department physicians communicate rapidly and clearly with patients who do not speak Romanian.

> **Attribution & Trademark Note:** The name **Coser** is a product name inspired by Romanian linguist Eugen Coșeriu. Coser is not endorsed by, developed by, or affiliated with Eugen Coșeriu or his estate. The splash illustration is original stylized artwork, not a historical photograph.

## Key Features

- **Persistent Interactive World Map:** Offline vector world map built from Natural Earth 110m polygons and Unicode CLDR data covering **257 ISO 3166-1 countries/territories** (including microstates and island states), always accessible in 1 tap during an active conversation.
- **CLDR Country-to-Language Mapping:** Displays official, regional, and widely spoken languages per country (e.g., Switzerland → German, French, Italian, Romansh; Spain → Spanish, Catalan, Basque, Galician), plus independent language search, regional BCP-47 variants, manual language override, and a patient confirmation prompt.
- **Dynamic Language Capability Registry:** Evaluates speech recognition (ASR), machine translation (MT), and text-to-speech (TTS) availability per language without ever silently substituting English.
- **Bidirectional Voice Conversation:** Large, accessible push-to-talk controls (`DOCTOR — ROMÂNĂ` and localized `PACIENT — [LANGUAGE]`), loudspeaker routing, echo/feedback prevention (ASR stops before TTS playback), replay, cancellation, optional transcript review, and interruption handling.
- **Emergency Phrase Library:** 11 clinical categories with reviewed translations (RO, EN, DE, ES, FR, IT, UK, HU, AR) and clearly badged automatic translation fallback for other languages.
- **Privacy & Medical Safety First:** No audio recordings saved, no persisted conversation history, no debug transcript logging, no camera/contacts/location permissions, and a prominent **"Încheie conversația și șterge sesiunea"** action.

## Screenshots

### Launch & Country / Language Selection

<table>
  <tr>
    <td align="center"><img src="app%20images/SmartSelect_20261217-085551_One%20UI%20Home.jpg" alt="Coser Launch Screen" width="240" /><br /><sub><b>Launch Screen</b></sub></td>
    <td align="center"><img src="app%20images/SmartSelect_20261217-085605.jpg" alt="Interactive World Map and Country Search" width="240" /><br /><sub><b>Interactive World Map &amp; Search</b></sub></td>
    <td align="center"><img src="app%20images/SmartSelect_20261217-085628.jpg" alt="Country Directory List" width="240" /><br /><sub><b>Country Directory (257 Territories)</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="app%20images/SmartSelect_20261217-085638.jpg" alt="Bangladesh Official Language Selection" width="240" /><br /><sub><b>Single-Official-Language Selection (Bangladesh → Bengali)</b></sub></td>
    <td align="center"><img src="app%20images/SmartSelect_20261217-090001.jpg" alt="India Multilingual Official Languages" width="240" /><br /><sub><b>Multilingual Country Selection (India → Hindi / English)</b></sub></td>
    <td align="center"><img src="app%20images/SmartSelect_20261217-090058.jpg" alt="Bidirectional Conversation Screen English and Romanian" width="240" /><br /><sub><b>Bidirectional Conversation (EN ↔ RO)</b></sub></td>
  </tr>
</table>

### Live Translation, Playback, Emergency Phrases & Safety

<table>
  <tr>
    <td align="center"><img src="app%20images/SmartSelect_20261217-085701.jpg" alt="Conversation Screen Romanian to Bengali" width="240" /><br /><sub><b>Conversation Ready &amp; Capability Notice (RO → BN)</b></sub></td>
    <td align="center"><img src="app%20images/Screenshot_20261217-085848.jpg" alt="Doctor Live Voice Recording" width="240" /><br /><sub><b>Active Recording with Timer &amp; Stop Control</b></sub></td>
    <td align="center"><img src="app%20images/Screenshot_20261217-085904.jpg" alt="Translated Bengali Text and Automatic Audio Playback" width="240" /><br /><sub><b>Translation &amp; Automatic Spoken Playback</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="app%20images/Screenshot_20261217-085917.jpg" alt="Emergency Phrase Library Romanian to Bengali" width="240" /><br /><sub><b>Emergency Phrase Library (RO → BN)</b></sub></td>
    <td align="center"><img src="app%20images/SmartSelect_20261217-090108.jpg" alt="Phone Positioning and Audio Routing Guide" width="240" /><br /><sub><b>Phone Positioning &amp; Audio Routing Guide</b></sub></td>
    <td align="center"><img src="app%20images/SmartSelect_20261217-090125.jpg" alt="Medical Safety and Privacy Sheet" width="240" /><br /><sub><b>Medical Safety &amp; Privacy Sheet</b></sub></td>
  </tr>
</table>

## Quick Verification

```bash
flutter analyze
flutter test
./tool/build_releases.sh
```

Prebuilt release APK (verified `minSdkVersion=29` / Android 10+):
`releases/android/coser-release.apk`

iOS release & simulator builds (compiled via GitHub Actions `.github/workflows/ios-release.yml` on `macos-15` and downloaded as workflow artifacts — not auto-committed to Git):
See [`releases/ios/README.md`](releases/ios/README.md) for artifact names (`coser-ios-simulator`, `coser-ios-unsigned-ipa`, and optional `coser-ios-release-signed-ipa`), download commands, and Apple signing requirements.

## Documentation

- [Architecture & Providers](docs/ARCHITECTURE.md)
- [Environment, Android 10 & iOS Build Guide](docs/ENVIRONMENT_AND_BUILD.md)
- [Worldwide Country & Language Support](docs/LANGUAGE_SUPPORT.md)
- [Manual Hardware & Acoustic Test Checklist](docs/MANUAL_TEST_CHECKLIST.md)
