# Compiling & Distributing the Coser iOS App with GitHub Actions

## Overview & Artifact Delivery Model

Because iOS apps require **macOS, Xcode, and CocoaPods** to compile, Coser uses the GitHub Actions workflow **`.github/workflows/ios-release.yml`** running on GitHub's cloud **`macos-15`** runner.

> **Important:** GitHub Actions does **not** automatically commit compiled iOS binaries back into `releases/ios/` in your Git repository. Every workflow run publishes downloadable **GitHub Actions Artifacts** (retained for 30 days) that you download from the workflow run page or via `gh run download`.

### Verified iOS Project Configuration
- **Bundle ID:** `com.coser.coser`
- **Minimum iOS Deployment Target:** **iOS 15.5** (`ios/Runner.xcodeproj/project.pbxproj` and `ios/Podfile`, required by `google_mlkit_translation`)
- **CocoaPods & Permissions:** `ios/Podfile` (`PERMISSION_MICROPHONE=1`, `PERMISSION_SPEECH_RECOGNIZER=1`) and `ios/Runner/Info.plist`
- **Native Audio Routing:** `ios/Runner/AppDelegate.swift`
- **CI Workflow:** `.github/workflows/ios-release.yml` (runs `flutter pub get`, `flutter analyze`, `flutter test`, `flutter precache --ios`, `flutter build ios --config-only --no-codesign`, `pod install --repo-update`, and Xcode builds)

---

## Understanding the Three iOS Artifacts

| GitHub Actions Artifact Name | File Inside Downloaded Artifact | Workflow Output Path | Built When | Can Install on Physical iPhone? | Purpose & Limitations |
| --- | --- | --- | --- | --- | --- |
| **`coser-ios-simulator`** | `coser-ios-simulator.app.zip` (contains `Runner.app`) | `releases/ios/coser-ios-simulator.app.zip` | **Always** (default & signed runs) | **No** (x86_64/arm64 Simulator slice only) | Install and test in macOS Xcode **iOS Simulator** |
| **`coser-ios-unsigned-ipa`** | `coser-release-unsigned.ipa` (contains `Payload/Runner.app/...`) | `releases/ios/coser-release-unsigned.ipa` | **Always** (default & signed runs) | **No** (unsigned `.ipa`; stock iOS rejects unsigned apps) | Standard `.ipa` archive built without Apple Developer credentials; requires re-signing or a sideloading tool (e.g., Sideloadly, AltStore, or local Apple signing) to install on a stock iPhone |
| **`coser-ios-release-signed-ipa`** | `coser-release.ipa` | `releases/ios/coser-release.ipa` | **Only** when `build_signed_ipa=true` AND Apple signing secrets are configured | **Yes** (via the selected Apple distribution channel) | Signed `.ipa` for physical iPhones, TestFlight, or App Store |

---

## Step 1: Triggering the Workflow (Default Mode — Simulator + Unsigned IPA)

No Apple Developer account or secrets are required for this mode.

### Option A — Via the GitHub Web UI
1. Open your repository on GitHub and click the **Actions** tab.
2. Select **iOS Release Build** (`.github/workflows/ios-release.yml`) in the left sidebar.
3. Click **Run workflow** (top-right).
4. Leave **`build_signed_ipa`** unchecked (`false`) and click **Run workflow**.
5. Once the run succeeds, open the run summary page and download from the **Artifacts** section:
   - `coser-ios-simulator`
   - `coser-ios-unsigned-ipa`

### Option B — Via the GitHub CLI (`gh`)
```bash
gh workflow run ios-release.yml
gh run watch
gh run download --name coser-ios-simulator --dir releases/ios
gh run download --name coser-ios-unsigned-ipa --dir releases/ios
```

### Option C — Automatic Build on Version Tags (`v*`)
Pushing a `v*` tag triggers the default (simulator + unsigned `.ipa`) build automatically:
```bash
git tag v1.0.0
git push origin v1.0.0
```

---

## Step 2: Building a Signed `.ipa` for Physical iPhones

Apple requires a valid **code-signing certificate** and **provisioning profile** matching bundle ID **`com.coser.coser`** before an unmodified physical iPhone will install an `.ipa`.

### Requirements by Distribution Method

| `export_method` | Apple Account Needed | Certificate Type | Provisioning Profile & Device Requirements |
| --- | --- | --- | --- |
| `ad-hoc` | Paid Apple Developer Program ($99/yr) | Apple Distribution (`.p12`) | Ad Hoc profile for `com.coser.coser`; each target iPhone's **UDID** must be registered in Apple Developer portal |
| `app-store` | Paid Apple Developer Program ($99/yr) | Apple Distribution (`.p12`) | App Store profile for `com.coser.coser`; distribute via **TestFlight** or **App Store Connect** (no manual UDID registration) |
| `development` | Apple Developer Program | Apple Development (`.p12`) | Development profile for `com.coser.coser`; target iPhone's **UDID** registered |
| `enterprise` | Apple Developer Enterprise Program | In-House Distribution (`.p12`) | Enterprise In-House profile for `com.coser.coser` |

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

| Secret Name | Required for Signed IPA | Description |
| --- | --- | --- |
| `APPLE_CERT_P12_BASE64` | Yes | Base64-encoded Apple `.p12` signing certificate |
| `APPLE_CERT_PASSWORD` | Yes (if `.p12` has a password) | Export password for the `.p12` certificate |
| `APPLE_PROVISIONING_PROFILE_BASE64` | Yes | Base64-encoded `.mobileprovision` profile for `com.coser.coser` |
| `APPLE_TEAM_ID` | Yes | 10-character Apple Developer Team ID |
| `KEYCHAIN_PASSWORD` | No | Optional temporary CI keychain password (defaults to `coser-temp-keychain`) |

### 3. Run the Signed IPA Build
**Via GitHub Web UI:**
1. Open **Actions → iOS Release Build → Run workflow**.
2. Check **`build_signed_ipa`** (`true`).
3. Select **`export_method`** (`ad-hoc`, `app-store`, `development`, or `enterprise`).
4. Click **Run workflow**.

**Via GitHub CLI (`gh`):**
```bash
gh workflow run ios-release.yml -f build_signed_ipa=true -f export_method=ad-hoc
gh run watch
gh run download --name coser-ios-release-signed-ipa --dir releases/ios
```

> **Fail-loud guarantee:** If `build_signed_ipa=true` is selected and any required secret is missing or signing fails, the workflow **fails explicitly** instead of silently substituting an unsigned bundle.

---

## Step 3: Installing & Testing the Downloaded Artifacts

- **iOS Simulator on macOS (`coser-ios-simulator.app.zip`):**
  ```bash
  unzip releases/ios/coser-ios-simulator.app.zip -d releases/ios/simulator
  open -a Simulator
  xcrun simctl install booted releases/ios/simulator/Runner.app
  xcrun simctl launch booted com.coser.coser
  ```
- **Unsigned IPA (`coser-release-unsigned.ipa`):**
  - Verify archive integrity and `Payload/Runner.app/Info.plist` structure locally:
    ```bash
    unzip -tq releases/ios/coser-release-unsigned.ipa
    unzip -Z1 releases/ios/coser-release-unsigned.ipa | grep -Fx "Payload/Runner.app/Info.plist"
    ```
  - **Testing on a physical iPhone:** Stock iOS will not install an unsigned `.ipa` directly. Re-sign and sideload `coser-release-unsigned.ipa` using a sideloading tool such as **Sideloadly** or **AltStore** (with a free or paid Apple ID), or install via a device environment that supports unsigned IPAs (such as TrollStore). Note that free Apple ID sideloading requires re-signing every 7 days.
- **Signed IPA on a Physical iPhone (`coser-release.ipa`):**
  - **Ad-Hoc / Development `.ipa`:** Install via Xcode (**Window → Devices and Simulators → +**), Apple Configurator 2, or:
    ```bash
    xcrun devicectl device install app --device <DEVICE_UDID> releases/ios/coser-release.ipa
    ```
  - **App Store / TestFlight `.ipa`:** Upload using Apple **Transporter** or App Store Connect API, then install on iPhones via the **TestFlight** app.

---

## Troubleshooting Missing Artifacts

- **Build succeeded, but `coser-ios-release-signed-ipa` is not listed:**
  You ran the workflow in default mode (`build_signed_ipa=false` or via a `v*` tag push). The unsigned `.ipa` (`coser-ios-unsigned-ipa`) is still available; to build a signed `.ipa`, re-run manually via **Run workflow** with `build_signed_ipa=true` after adding the Apple signing secrets.
- **Files do not appear in `releases/ios/` in the Git repository:**
  Expected behavior. GitHub Actions uploads artifacts to the workflow run's **Artifacts** section rather than committing binary files to Git. Download them from the Actions run page or with `gh run download`.
- **Downloaded artifact from GitHub Web UI is a `.zip` containing the `.ipa` or `.app.zip`:**
  GitHub Web UI wraps every artifact in a top-level archive (`coser-ios-unsigned-ipa.zip` → `coser-release-unsigned.ipa`, or `coser-ios-simulator.zip` → `coser-ios-simulator.app.zip`). Unzip the outer GitHub artifact once (or use `gh run download`, which unwraps it automatically).
- **Signed IPA step fails with certificate/profile mismatch:**
  Verify that the provisioning profile's App ID matches `com.coser.coser`, matches the chosen `export_method`, and was generated with the same certificate uploaded in `APPLE_CERT_P12_BASE64`.

---

## Alternative: Local macOS + Xcode Build

On a local Mac with Xcode and CocoaPods installed:

```bash
flutter pub get
./tool/build_releases.sh
```

This script places the compiled outputs directly into your local `releases/ios/` directory (`coser-ios-simulator.app.zip` plus `coser-release.ipa` when signing is configured in Xcode, or `coser-release-unsigned.app.zip` otherwise).
