# iOS Release & Simulator Artifacts

## Current Status

No compiled iOS binary (`.ipa` or `.app`) is committed in this directory yet because the local build workstation runs **Ubuntu Linux**, where **macOS, Xcode, and the Apple iOS SDK are unavailable**.

The iOS project has been verified and configured for Release builds:
- Bundle ID: `com.coser.coser`
- Minimum iOS Deployment Target: **iOS 15.5** (`ios/Runner.xcodeproj/project.pbxproj` and `ios/Podfile`, matching `google_mlkit_translation`'s minimum requirement)
- CocoaPods configuration: `ios/Podfile` with `PERMISSION_MICROPHONE=1` and `PERMISSION_SPEECH_RECOGNIZER=1` macros for `permission_handler`
- Native audio session routing & permissions: `ios/Runner/AppDelegate.swift` and `ios/Runner/Info.plist`
- Cloud macOS CI pipeline: `.github/workflows/ios-release.yml` (runs on GitHub-hosted `macos-15` with Xcode)

---

## Option 1 (Recommended): Cloud macOS Build via GitHub Actions

A ready-to-run workflow is configured at `.github/workflows/ios-release.yml`.

### 1. Push the project to a GitHub repository
```bash
git init
git add .
git commit -m "Add Coser app and iOS release workflow"
gh repo create coser --private --source=. --remote=origin --push
```

### 2. Trigger the unsigned iOS Release + Simulator build (no Apple Developer account required)
```bash
gh workflow run ios-release.yml
```
Wait for completion and download the artifacts directly into `releases/ios/`:
```bash
gh run watch
gh run download --name coser-ios-release-artifacts --dir releases/ios
```
This produces:
- `releases/ios/coser-release-unsigned.app.zip` — Xcode Release build (`flutter build ios --release --no-codesign`)
- `releases/ios/coser-ios-simulator.app.zip` — iOS Simulator build (`flutter build ios --simulator`)

### 3. Build a signed, distributable `.ipa` (for physical iPhones / TestFlight / App Store)

Installing on a physical iPhone requires an **Apple Developer Program** account, a signing certificate (`.p12`), and a provisioning profile (`.mobileprovision`) matching `com.coser.coser`.

Add the following **Repository Secrets** in GitHub (`Settings → Secrets and variables → Actions`):

| Secret Name | Description |
| --- | --- |
| `APPLE_CERT_P12_BASE64` | Base64-encoded Apple Distribution or Development `.p12` certificate (`base64 -i cert.p12 \| pbcopy`) |
| `APPLE_CERT_PASSWORD` | Export password for the `.p12` certificate |
| `APPLE_PROVISIONING_PROFILE_BASE64` | Base64-encoded `.mobileprovision` profile for `com.coser.coser` |
| `APPLE_TEAM_ID` | 10-character Apple Developer Team ID |
| `KEYCHAIN_PASSWORD` | *(Optional)* Temporary CI keychain password |

Then trigger the signed build:
```bash
gh workflow run ios-release.yml -f build_signed_ipa=true -f export_method=ad-hoc
gh run watch
gh run download --name coser-ios-release-artifacts --dir releases/ios
```
This downloads `releases/ios/coser-release.ipa` alongside `releases/ios/coser-ios-simulator.app.zip`.

---

## Option 2: Local macOS + Xcode Build

On any macOS machine with Xcode and CocoaPods installed:

```bash
flutter pub get
./tool/build_releases.sh
```

Or run the commands individually:
1. **iOS Simulator build (testing on macOS Simulator):**
   ```bash
   (cd ios && pod install)
   flutter build ios --simulator
   ```
2. **Unsigned iOS Release bundle:**
   ```bash
   flutter build ios --release --no-codesign
   ```
3. **Signed `.ipa` (after configuring signing in `ios/Runner.xcworkspace`):**
   ```bash
   flutter build ipa --release
   cp build/ios/ipa/*.ipa releases/ios/coser-release.ipa
   ```

---

## Installing & Testing the Built Artifacts

- **iOS Simulator (`coser-ios-simulator.app.zip`):**
  ```bash
  unzip releases/ios/coser-ios-simulator.app.zip -d releases/ios/simulator
  open -a Simulator
  xcrun simctl install booted releases/ios/simulator/Runner.app
  xcrun simctl launch booted com.coser.coser
  ```
- **Physical iPhone (`coser-release.ipa`):**
  - **Ad-Hoc / Development `.ipa`:** Install via Xcode **Devices and Simulators** (`Window → Devices and Simulators → +`), Apple Configurator 2, or `xcrun devicectl device install app --device <UDID> releases/ios/coser-release.ipa`.
  - **App Store / TestFlight `.ipa`:** Upload using Apple **Transporter** or `xcrun altool` / App Store Connect API.
  - Note: Unsigned Release `.app` bundles cannot be installed directly on unmodified physical iPhones without re-signing with a valid Apple certificate and provisioning profile.
