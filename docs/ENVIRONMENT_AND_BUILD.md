# Environment, Configuration, and Platform Builds

## Verified Build Environment (Linux Host)

- **Flutter:** 3.50.3 (channel stable)
- **Dart:** 3.14.3
- **JDK:** Eclipse Temurin JDK 17 (`javac 17`)
- **Android SDK:** Platforms 34, 35, 36; Build-Tools 36.0.0; NDK r28c
- **Target Minimum Android:** **Android 10 (API 29)** — verified in the built APK via `aapt2 dump badging` (`minSdkVersion:'29'`).

## Building & Installing on Android 10+

```bash
flutter pub get
flutter analyze
flutter test
./tool/build_releases.sh
```

Output APK:
`releases/android/coser-release.apk`

Install onto an Android 10+ device over USB:
```bash
adb install -r releases/android/coser-release.apk
```

Verify APK manifest compatibility:
```bash
$ANDROID_HOME/build-tools/36.0.0/aapt2 dump badging releases/android/coser-release.apk | grep -E "minSdkVersion|targetSdkVersion|uses-permission"
```

## Optional Cloud Translation Backend Configuration

Coser works out of the box with on-device Google ML Kit translation (59 languages) and never embeds API keys in source code. To enable an optional hospital-hosted cloud translation proxy (LibreTranslate-compatible JSON endpoint `{q, source, target, format}`):

```bash
flutter build apk --release \
  --dart-define=COSER_TRANSLATE_ENDPOINT=https://translate.hospital.internal/translate \
  --dart-define=COSER_TRANSLATE_TOKEN=YOUR_RUNTIME_TOKEN
```

## Building on iOS (macOS + Xcode Required)

> **Honest Environment Limitation:** This project was built and verified on Ubuntu Linux, where Xcode and the iOS SDK are unavailable. All iOS platform files (`ios/Runner/Info.plist` permissions, `ios/Runner/AppDelegate.swift` `AVAudioSession` routing, and `AppIcon.appiconset` / `LaunchImage.imageset` assets) are generated and ready, but the `.ipa` / Xcode archive must be compiled and verified on macOS with Xcode.

On macOS with Xcode installed:
```bash
flutter pub get
(cd ios && pod install)
./tool/build_releases.sh
```

This outputs `releases/ios/coser-release.ipa` when Apple signing credentials are configured, or falls back to an unsigned Release bundle at `releases/ios/Runner.app` via `flutter build ios --release --no-codesign`. Open `ios/Runner.xcworkspace` in Xcode to configure signing and deploy to an iOS device.

## Regenerating Assets & Datasets

- Brand icons & splash illustration: `python3 tool/generate_assets.py`
- Natural Earth 110m map & Unicode CLDR country-language dataset: `python3 tool/build_datasets.py`
