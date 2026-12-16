# Manual Hardware & Acoustic Test Checklist

Execute this checklist on a physical **Android 10 (API 29)** device, a modern Android device, and an **iOS** device before any clinical pilot.

## 1. Installation & Permissions
- [ ] Install `coser-release.apk` on Android 10 device (`adb install -r releases/android/coser-release.apk`).
- [ ] Verify app icon shows crisp red globe outline + central red medical cross on white background.
- [ ] Verify launch screen displays briefly and opens immediately to the world map without blocking.
- [ ] Confirm NO camera, contacts, or location permissions are requested at launch or during use.
- [ ] Confirm microphone permission is requested ONLY when tapping a microphone button for the first time.
- [ ] Deny microphone permission once → verify clear Romanian explanation appears without crashing.

## 2. World Map & Country-to-Language Selection
- [ ] Tap Switzerland (`CH`) on the map → verify German, French, Italian, and Romansh are shown.
- [ ] Tap Spain (`ES`) on the map → verify Spanish, Catalan, Basque, and Galician are shown.
- [ ] Search for a microstate (e.g., `Malta` or `Andorra`) → verify it appears and maps languages.
- [ ] Use "Caută limbă direct" to manually override language independent of country.
- [ ] Select Romansh (`rm`) without cloud proxy → verify "Limbă nesuportată" is displayed and English is NOT substituted.

## 3. Two-Way Voice Conversations (Required Initial Pairs)

Place the phone vertically between Doctor (bottom edge / primary mic) and Patient (top edge).

### Pair A: Romanian ↔ English (`en-US` / `en-GB`)
- [ ] Doctor speaks: *"Unde vă doare?"* → verify Romanian transcript, English translation, and clear loudspeaker playback.
- [ ] Patient responds: *"I have chest pain since this morning."* → verify English transcript, Romanian translation, and clear loudspeaker playback.
- [ ] Verify TTS playback does NOT trigger a new ASR recording (no feedback loop).
- [ ] Tap Replay button → verify translation replays cleanly over loudspeaker.

### Pair B: Romanian ↔ German (`de-DE` / `de-AT`)
- [ ] Switch language via the persistent 1-tap map header without losing prior session controls.
- [ ] Doctor speaks: *"Aveți alergii la medicamente?"* → verify German translation & audio playback.
- [ ] Patient responds: *"Ich bin allergisch gegen Penicillin."* → verify allergy negation/medication name is preserved in Romanian translation.

### Pair C: Romanian ↔ Spanish (`es-ES` / `es-MX`)
- [ ] Doctor speaks: *"Puteți să respirați normal?"* → verify Spanish translation & audio playback.
- [ ] Patient responds: *"No puedo respirar bien."* → verify negation (*"Nu pot..."*) is preserved accurately.

## 4. Acoustic, Interruption & Failure Behavior
- [ ] Test in a realistic noisy environment (~65–75 dB background chatter) and record end-to-end latency.
- [ ] Connect a Bluetooth headset → verify audio routes cleanly without hanging.
- [ ] Trigger an incoming phone call mid-recording → verify Coser cancels cleanly and returns to ready state afterward.
- [ ] Background the app mid-recording → verify microphone stops immediately.
- [ ] Turn on Airplane Mode after ML Kit models are downloaded → verify offline MT works and online-only failures preserve the original transcript.
- [ ] Tap **"Încheie conversația și șterge sesiunea"** → verify history count drops to 0 and all transcripts are wiped.
