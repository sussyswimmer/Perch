#!/bin/bash
# Builds build/Perch.app with the Command Line Tools (no Xcode needed).
# PERCH_BUILD_DIR names another folder for the output (Scripts/package.sh uses dist).
set -euo pipefail
cd "$(dirname "$0")"

BUILD="${PERCH_BUILD_DIR:-build}"
APP="$BUILD/Perch.app"
mkdir -p "$BUILD"
# The screen glow is Rimlight's (vendor/Rimlight/README.md): a small C part, compiled here, and
# its engine, a library that goes into the app further down. The library is linked weakly, so a
# copy of Perch without it still opens. The audio tap the glow listens through needs macOS 14.4.
GLOW="$BUILD/CRimlight"
mkdir -p "$GLOW"
for SOURCE in Sources/CRimlight/*.c; do
  clang -O2 -target arm64-apple-macos14.4 -I Sources/CRimlight/include \
    -c "$SOURCE" -o "$GLOW/$(basename "$SOURCE" .c).o"
done
swiftc -O -parse-as-library -swift-version 5 \
  -target arm64-apple-macos14.4 \
  -module-cache-path "$BUILD/ModuleCache" \
  -I Sources/CRimlight/include \
  Sources/Perch/*.swift "$GLOW"/*.o \
  -L vendor/Rimlight -Xlinker -weak-lRimlightCore \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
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
# The pictures the Portal arrivals are made of.
if [ -d Resources/Portal ]; then
  cp -R Resources/Portal "$APP/Contents/Resources/Portal"
fi
# The Fur and Clay icon packs of Settings > Icons.
if [ -d Resources/IconPacks ]; then
  cp -R Resources/IconPacks "$APP/Contents/Resources/IconPacks"
fi
# The What's New pages, one folder per version, and the typefaces they are set in (OFL).
if [ -d Resources/WhatsNew ]; then
  cp -R Resources/WhatsNew "$APP/Contents/Resources/WhatsNew"
fi
# The stickers the GIF tile offers (Noto Emoji Animation, CC BY 4.0; see their CREDITS.txt).
if [ -d Resources/Stickers ]; then
  cp -R Resources/Stickers "$APP/Contents/Resources/Stickers"
fi
# The film of Perch and its last frame (Scripts/make-intro.sh draws them, IntroFilm.swift plays them).
if [ -d Resources/Intro ]; then
  cp -R Resources/Intro "$APP/Contents/Resources/Intro"
fi
# The film's lines over the mark, for Perch Cleaner's window and its plate in Settings.
if [ -d Resources/Cleaner ]; then
  cp -R Resources/Cleaner "$APP/Contents/Resources/Cleaner"
fi
# The engine of the screen glow, and its shader. Metal compiles the shader when the glow first
# starts and cannot follow an #include, so the header goes into the file here.
mkdir -p "$APP/Contents/Frameworks"
cp vendor/Rimlight/libRimlightCore.dylib "$APP/Contents/Frameworks/libRimlightCore.dylib"
awk 'FNR == NR { header = header $0 "\n"; next }
     /^#include "glow_math.h"/ { printf "%s", header; next }
     { print }' Sources/CRimlight/include/glow_math.h Resources/Glow/Glow.metal > "$APP/Contents/Resources/Glow.metal"
# The page that draws the lyrics on the desktop. It is built from the Undertone folder
# (cd Undertone && pnpm install && pnpm build) and kept in the repository, so this script needs no Node.
if [ -d Resources/Lyrics ]; then
  cp -R Resources/Lyrics "$APP/Contents/Resources/Lyrics"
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
# The helper and the programs in it first, each one, then the glow's library, then the extension
# with its sandbox, then the app around them.
if [ -d "$HELPER" ]; then
  for PART in "$HELPER"/Contents/MacOS/* "$HELPER"/Contents/Frameworks/*.dylib; do
    if [ "$(basename "$PART")" != PerchWheel ]; then "${SIGN[@]}" "$PART"; fi
  done
  "${SIGN[@]}" "$HELPER"
fi
"${SIGN[@]}" "$APP/Contents/Frameworks/libRimlightCore.dylib"
"${SIGN[@]}" --entitlements Resources/PerchFinder.entitlements "$APPEX"
"${SIGN[@]}" "$APP"
echo "Built $APP (signed: ${IDENTITY:-ad-hoc})"
