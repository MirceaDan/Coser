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

## Quick Verification

```bash
flutter analyze
flutter test
./tool/build_releases.sh
```

Prebuilt release APK (verified `minSdkVersion=29` / Android 10+):
`releases/android/coser-release.apk`

iOS release artifacts directory (requires macOS + Xcode):
`releases/ios/`

## Documentation

- [Architecture & Providers](docs/ARCHITECTURE.md)
- [Environment, Android 10 & iOS Build Guide](docs/ENVIRONMENT_AND_BUILD.md)
- [Worldwide Country & Language Support](docs/LANGUAGE_SUPPORT.md)
- [Manual Hardware & Acoustic Test Checklist](docs/MANUAL_TEST_CHECKLIST.md)
