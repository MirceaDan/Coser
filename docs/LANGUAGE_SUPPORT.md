# Worldwide Country & Language Support

## Country & Territory Coverage

- **Total Countries & Territories:** **257** ISO 3166-1 territories (sourced from Unicode CLDR `territoryInfo` and `localeDisplayNames` in Romanian and English).
- **Vector World Map:** **174** simplified Natural Earth 110m Admin 0 country polygons + clickable proximity markers for microstates and small island territories (Andorra, Monaco, Malta, Singapore, Maldives, Vatican, Barbados, Seychelles, etc.).
- **Total Cataloged Languages:** **365** languages with CLDR country associations (official, de facto official, regional official, minority official, widely spoken) and native autonyms.

## Translation & Speech Pipeline Coverage

| Capability Tier | Count | Languages / Details |
| --- | --- | --- |
| **On-Device Neural MT (Google ML Kit)** | 59 | `af, sq, ar, be, bg, bn, ca, zh, hr, cs, da, nl, en, eo, et, fi, fr, gl, ka, de, el, gu, ht, he, hi, hu, is, id, ga, it, ja, kn, ko, lv, lt, mk, ms, mt, mr, nb/no, fa, pl, pt, ro, ru, sk, sl, es, sw, sv, tl, ta, te, th, tr, uk, ur, vi, cy` |
| **Reviewed Emergency Phrases** | 9 | Romanian (`ro`), English (`en`), German (`de`), Spanish (`es`), French (`fr`), Italian (`it`), Ukrainian (`uk`), Hungarian (`hu`), Arabic (`ar`) |
| **Auto-Translated Emergency Phrases** | 50 additional | Any ML Kit language not in the 9 reviewed languages is automatically translated and explicitly badged **"Traducere automată"**. |
| **Unsupported Languages** | Remaining CLDR languages (e.g., `rm` Romansh) | Explicitly marked **"Limbă nesuportată"** unless a cloud translation proxy supporting the language is configured. Coser **never** silently substitutes English. |

## Testing Status (Honest Reporting)

| Language Pair | Automated Pipeline Tests | Physical Hardware / Acoustic Testing |
| --- | --- | --- |
| Romanian ↔ English (`en-US`, `en-GB`) | Passed (deterministic mock providers + capability registry + widget tests) | Not yet executed (no physical Android/iOS phone attached to this build host) |
| Romanian ↔ German (`de-DE`, `de-AT`, `de-CH`) | Passed | Not yet executed |
| Romanian ↔ Spanish (`es-ES`, `es-MX`) | Passed | Not yet executed |
| All other languages | Capability registry & dataset mapping verified | Not yet executed |

## Remaining Limitations

1. **Physical Device Testing:** Real microphone pickup, loudspeaker intelligibility in noisy emergency departments, Bluetooth headset switching, and end-to-end latency must be validated on physical Android 10+ and iOS devices using `docs/MANUAL_TEST_CHECKLIST.md`.
2. **First-Use Offline Pack Download:** Google ML Kit requires ~30 MB per language model to be downloaded once over the internet before full offline translation works.
3. **Platform ASR/TTS Availability:** Actual on-device ASR and TTS availability depends on the speech engines and voice packs installed on the specific Android/iOS device.
4. **Clinical Review:** Emergency phrase translations should be signed off by qualified medical translators and emergency clinicians before clinical deployment.
5. **Not a Certified Medical Device:** Coser is a communication aid prototype and is not CE/MDR-certified or GDPR-audited for production hospital deployment without institutional DPIA and provider evaluation.
