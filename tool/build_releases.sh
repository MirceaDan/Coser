#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ANDROID_OUT_DIR="$ROOT_DIR/releases/android"
IOS_OUT_DIR="$ROOT_DIR/releases/ios"

mkdir -p "$ANDROID_OUT_DIR" "$IOS_OUT_DIR"

echo "==> Building Android release APK..."
(
  cd "$ROOT_DIR"
  flutter build apk --release
)

BUILT_APK="$ROOT_DIR/build/app/outputs/flutter-apk/app-release.apk"
TARGET_APK="$ANDROID_OUT_DIR/coser-release.apk"
if [[ ! -f "$BUILT_APK" ]]; then
  echo "ERROR: Expected APK not found at $BUILT_APK" >&2
  exit 1
fi

cp "$BUILT_APK" "$TARGET_APK"
echo "==> Android release APK copied to: $TARGET_APK"

# Clean redundant APK copies from default Flutter/Gradle output folders after verification
if [[ -s "$TARGET_APK" ]]; then
  rm -rf "$ROOT_DIR/build/app/outputs/flutter-apk" "$ROOT_DIR/build/app/outputs/apk/release"
  echo "==> Removed redundant APK build artifacts from build/app/outputs/."
fi

echo "==> Building iOS Release artifact..."
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "SKIPPED: iOS Release builds require macOS and Xcode (current host: $(uname -s))."
  echo "See $IOS_OUT_DIR/README.md for macOS/Xcode release build steps."
  exit 0
fi

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "SKIPPED: xcodebuild not found on PATH."
  exit 0
fi

(
  cd "$ROOT_DIR"
  if flutter build ipa --release; then
    IPA_FILE="$(find "$ROOT_DIR/build/ios/ipa" -maxdepth 1 -name '*.ipa' | head -n 1 || true)"
    if [[ -n "$IPA_FILE" && -f "$IPA_FILE" ]]; then
      cp "$IPA_FILE" "$IOS_OUT_DIR/coser-release.ipa"
      echo "==> Signed iOS IPA copied to: $IOS_OUT_DIR/coser-release.ipa"
      rm -rf "$ROOT_DIR/build/ios/ipa" "$ROOT_DIR/build/ios/archive"
    fi
  else
    echo "Signed IPA failed (likely missing Apple signing credentials); falling back to unsigned Release .app bundle..."
    flutter build ios --release --no-codesign
    APP_BUNDLE="$ROOT_DIR/build/ios/iphoneos/Runner.app"
    if [[ -d "$APP_BUNDLE" ]]; then
      rm -rf "$IOS_OUT_DIR/Runner.app"
      cp -R "$APP_BUNDLE" "$IOS_OUT_DIR/Runner.app"
      echo "==> Unsigned iOS Release app bundle copied to: $IOS_OUT_DIR/Runner.app"
      rm -rf "$ROOT_DIR/build/ios/iphoneos"
    fi
  fi
)
