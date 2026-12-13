#!/bin/bash
# Builds build/Perch.app with the Command Line Tools (no Xcode needed).
# PERCH_BUILD_DIR names another folder for the output (Scripts/package.sh uses dist).
set -euo pipefail
cd "$(dirname "$0")"

BUILD="${PERCH_BUILD_DIR:-build}"
APP="$BUILD/Perch.app"
mkdir -p "$BUILD"
swiftc -O -parse-as-library -swift-version 5 \
  -target arm64-apple-macos14.4 \
  -module-cache-path "$BUILD/ModuleCache" \
  Sources/Perch/*.swift \
  -o "$BUILD/Perch"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mv "$BUILD/Perch" "$APP/Contents/MacOS/Perch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
# The page and fonts that Carrier serves to a phone.
if [ -d Resources/Carrier ]; then
  cp -R Resources/Carrier "$APP/Contents/Resources/Carrier"
fi
# The What's New pages, one folder per version, and the typefaces they are set in (OFL).
if [ -d Resources/WhatsNew ]; then
  cp -R Resources/WhatsNew "$APP/Contents/Resources/WhatsNew"
fi
# The film of Perch and its last frame (Scripts/make-intro.sh draws them, IntroFilm.swift plays them).
if [ -d Resources/Intro ]; then
  cp -R Resources/Intro "$APP/Contents/Resources/Intro"
fi
# The film's lines over the mark, for Perch Cleaner's window and its plate in Settings.
if [ -d Resources/Cleaner ]; then
  cp -R Resources/Cleaner "$APP/Contents/Resources/Cleaner"
fi
# The wheel: a helper app of its own that Perch runs as a child process, with its FFmpeg, bsdtar
# and PDFium beside it. Scripts/wheel.sh builds vendor/Perch Wheel.app. Without it Perch still
# builds, and the Wheel pane says the helper is missing.
HELPER="$APP/Contents/Helpers/Perch Wheel.app"
if [ -d "vendor/Perch Wheel.app" ]; then
  mkdir -p "$APP/Contents/Helpers"
  ditto "vendor/Perch Wheel.app" "$HELPER"
  # The helper shows Perch's icon wherever macOS draws one for it; give it the current one.
  if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns "$HELPER/Contents/Resources/icon.icns"; fi
fi
# Perch Listen, the helper that runs the speech model for dictation. Scripts/listen.sh builds
# vendor/PerchListen. Without it Perch still builds, and Settings, Dictation says it is missing.
# The model itself is not in the app: Perch downloads it when someone asks for it.
LISTEN="$APP/Contents/Helpers/PerchListen"
if [ -f vendor/PerchListen ]; then
  mkdir -p "$APP/Contents/Helpers"
  cp vendor/PerchListen "$LISTEN"
fi
# The licenses of the code Perch carries from others.
if [ -d Resources/Licenses ]; then
  cp -R Resources/Licenses "$APP/Contents/Resources/Licenses"
fi
# The Finder Sync extension that adds New File to Finder's menus. It goes inside the app, and
# Finder loads it only if it is sandboxed.
APPEX="$APP/Contents/PlugIns/PerchFinder.appex"
swiftc -O -parse-as-library -swift-version 5 \
  -target arm64-apple-macos14.0 \
  -module-cache-path "$BUILD/ModuleCache" \
  -module-name PerchFinder -application-extension \
  -Xlinker -e -Xlinker _NSExtensionMain \
  Sources/PerchFinder/*.swift \
  -o "$BUILD/PerchFinder"
mkdir -p "$APPEX/Contents/MacOS"
mv "$BUILD/PerchFinder" "$APPEX/Contents/MacOS/PerchFinder"
cp Resources/PerchFinder-Info.plist "$APPEX/Contents/Info.plist"
# Signing. macOS keeps Screen Recording, Accessibility and Automation grants with the signature
# they were given to. An ad-hoc signature is new on every build, so each build loses them while
# System Settings still shows Perch switched on. Scripts/signing.sh makes an identity that stays
# the same, and it is used here when it is there. Or name an identity from your own keychain in
# PERCH_SIGN_IDENTITY, or on one line in the file .signing-identity. With none of these: ad-hoc.
IDENTITY="${PERCH_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ] && [ -f .signing-identity ]; then
  IDENTITY="$(head -n 1 .signing-identity)"
fi
SIGN_DIR="${PERCH_SIGN_DIR:-$HOME/.perch-signing}"
SIGN_KEYCHAIN=""
if [ -z "$IDENTITY" ] && [ -f "$SIGN_DIR/signing.keychain-db" ] && [ -f "$SIGN_DIR/password" ]; then
  IDENTITY="Perch Local Signing"
  SIGN_KEYCHAIN="$SIGN_DIR/signing.keychain-db"
  security unlock-keychain -p "$(cat "$SIGN_DIR/password")" "$SIGN_KEYCHAIN"
fi
SIGN=(codesign --force --sign "${IDENTITY:--}")
if [ -n "$SIGN_KEYCHAIN" ]; then SIGN+=(--keychain "$SIGN_KEYCHAIN"); fi
# The helper and the programs in it first, each one, then the extension with its sandbox, then
# the app around them.
if [ -d "$HELPER" ]; then
  for PART in "$HELPER"/Contents/MacOS/* "$HELPER"/Contents/Frameworks/*.dylib; do
    if [ "$(basename "$PART")" != PerchWheel ]; then "${SIGN[@]}" "$PART"; fi
  done
  "${SIGN[@]}" "$HELPER"
fi
if [ -f "$LISTEN" ]; then "${SIGN[@]}" "$LISTEN"; fi
"${SIGN[@]}" --entitlements Resources/PerchFinder.entitlements "$APPEX"
"${SIGN[@]}" "$APP"
echo "Built $APP (signed: ${IDENTITY:-ad-hoc})"
