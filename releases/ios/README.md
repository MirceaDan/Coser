# Compiling the Coser iOS App with GitHub Actions

## Overview & Current Status

Because iOS apps require **macOS, Xcode, and CocoaPods** to compile, Coser includes a ready-to-run GitHub Actions workflow at **`.github/workflows/ios-release.yml`** that compiles the app on GitHub's cloud **`macos-15`** runner.

### Verified iOS Project Configuration
- **Bundle ID:** `com.coser.coser`
- **Minimum iOS Deployment Target:** **iOS 15.5** (`ios/Runner.xcodeproj/project.pbxproj` and `ios/Podfile`, required by `google_mlkit_translation`)
- **CocoaPods & Permissions:** `ios/Podfile` (`PERMISSION_MICROPHONE=1`, `PERMISSION_SPEECH_RECOGNIZER=1`) and `ios/Runner/Info.plist`
- **Native Audio Routing:** `ios/Runner/AppDelegate.swift`
- **CI Workflow:** `.github/workflows/ios-release.yml` (runs `flutter pub get`, `flutter analyze`, `flutter test`, `pod install --repo-update`, and Xcode Release + Simulator builds)

---

## Step 1: Push the Repository to GitHub

If your local workspace is not yet pushed to GitHub:

```bash
git init
git add .
git commit -m "Add Coser app and iOS GitHub Actions workflow"
gh repo create coser --private --source=. --remote=origin --push
```

> **Note:** Make sure GitHub Actions is enabled for the repository (`Settings → Actions → General → Allow all actions and reusable workflows`). Private repositories include free monthly Actions minutes (macOS runners consume minutes at a 10× multiplier; public repositories are free).

---

## Step 2: Compile an Unsigned iOS Release + Simulator Build (No Apple Developer Account Required)

This compiles the full iOS Release `.app` bundle and an iOS Simulator `.app` bundle without needing any Apple certificates or secrets.

### Option A — Via the GitHub Web UI
1. Open your repository on GitHub and click the **Actions** tab.
2. In the left sidebar, select **iOS Release Build** (`.github/workflows/ios-release.yml`).
3. Click **Run workflow** (top-right dropdown).
4. Leave **`build_signed_ipa`** unchecked (`false`) and click **Run workflow**.
5. Wait for the `Build iOS Release & Simulator (macOS / Xcode)` job to turn green.
6. Scroll to the **Artifacts** section at the bottom of the workflow run page and download **`coser-ios-release-artifacts`**.

### Option B — Via the GitHub CLI (`gh`)
```bash
gh workflow run ios-release.yml
gh run watch
gh run download --name coser-ios-release-artifacts --dir releases/ios
```

### Option C — Automatic Build on Version Tags (`v*`)
Pushing any tag starting with `v` automatically triggers the workflow:
```bash
git tag v1.0.0
git push origin v1.0.0
```

### Output Artifacts (Unsigned Build)
- `releases/ios/coser-release-unsigned.app.zip` — Xcode Release bundle (`flutter build ios --release --no-codesign`)
- `releases/ios/coser-ios-simulator.app.zip` — iOS Simulator bundle (`flutter build ios --simulator`)

---

## Step 3: Compile a Signed `.ipa` for Physical iPhones / TestFlight / App Store

Installing on an unmodified physical iPhone requires an **Apple Developer Program** account, a signing certificate (`.p12`), and a provisioning profile (`.mobileprovision`) for bundle ID **`com.coser.coser`**.

### 1. Base64-encode your certificate and provisioning profile
On **Linux**:
```bash
base64 -w 0 path/to/certificate.p12
base64 -w 0 path/to/coser.mobileprovision
```
On **macOS**:
```bash
base64 -i path/to/certificate.p12 | pbcopy
base64 -i path/to/coser.mobileprovision | pbcopy
```

### 2. Add GitHub Repository Secrets
In GitHub, go to **`Settings → Secrets and variables → Actions → New repository secret`** and add:

| Secret Name | Required | Description |
| --- | --- | --- |
| `APPLE_CERT_P12_BASE64` | Yes | Base64-encoded Apple Distribution or Development `.p12` certificate |
| `APPLE_CERT_PASSWORD` | Yes | Password used when exporting the `.p12` certificate |
| `APPLE_PROVISIONING_PROFILE_BASE64` | Yes | Base64-encoded `.mobileprovision` profile matching `com.coser.coser` |
| `APPLE_TEAM_ID` | Yes | 10-character Apple Developer Team ID (from Apple Developer portal) |
| `KEYCHAIN_PASSWORD` | No | Optional password for the temporary CI keychain (defaults to `coser-temp-keychain`) |

### 3. Run the Signed Build
**Via GitHub Web UI:**
1. Open **Actions → iOS Release Build → Run workflow**.
2. Check **`build_signed_ipa`** (`true`).
3. Choose **`export_method`**:
   - `ad-hoc` — direct installation on registered test iPhones
   - `app-store` — upload to TestFlight / App Store Connect
   - `development` — development testing
   - `enterprise` — Apple Developer Enterprise Program distribution
4. Click **Run workflow** and download **`coser-ios-release-artifacts`** when finished.

**Via GitHub CLI (`gh`):**
```bash
gh workflow run ios-release.yml -f build_signed_ipa=true -f export_method=ad-hoc
gh run watch
gh run download --name coser-ios-release-artifacts --dir releases/ios
```

### Output Artifacts (Signed Build)
- `releases/ios/coser-release.ipa` — signed, distributable iOS application archive
- `releases/ios/coser-ios-simulator.app.zip` — iOS Simulator bundle

*(Artifacts are retained on GitHub for 30 days, and temporary signing files/keychains are automatically deleted at the end of every CI job.)*

---

## Step 4: Installing & Testing the Built Artifacts

- **iOS Simulator (`coser-ios-simulator.app.zip` on macOS):**
  ```bash
  unzip releases/ios/coser-ios-simulator.app.zip -d releases/ios/simulator
  open -a Simulator
  xcrun simctl install booted releases/ios/simulator/Runner.app
  xcrun simctl launch booted com.coser.coser
  ```
- **Physical iPhone (`coser-release.ipa`):**
  - **Ad-Hoc / Development `.ipa`:** Install via Xcode (**Window → Devices and Simulators → +**), Apple Configurator 2, or:
    ```bash
    xcrun devicectl device install app --device <DEVICE_UDID> releases/ios/coser-release.ipa
    ```
  - **App Store / TestFlight `.ipa`:** Upload using Apple **Transporter** or the App Store Connect API.
  - *Note:* Unsigned `.app` bundles (`coser-release-unsigned.app.zip`) cannot be installed directly on unmodified physical iPhones without re-signing.

---

## Alternative: Local macOS + Xcode Build

If you have access to a local Mac with Xcode and CocoaPods installed:

```bash
flutter pub get
./tool/build_releases.sh
```

Or run each target manually:
```bash
(cd ios && pod install)
flutter build ios --simulator
flutter build ios --release --no-codesign
# For a signed .ipa (after configuring signing in ios/Runner.xcworkspace):
flutter build ipa --release && cp build/ios/ipa/*.ipa releases/ios/coser-release.ipa
```
