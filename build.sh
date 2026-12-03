#!/bin/bash
# Builds build/Perch.app with the Command Line Tools (no Xcode needed).
# PERCH_BUILD_DIR names another folder for the output (Scripts/package.sh uses dist).
set -euo pipefail
cd "$(dirname "$0")"

BUILD="${PERCH_BUILD_DIR:-build}"
APP="$BUILD/Perch.app"
mkdir -p "$BUILD"
swiftc -O -parse-as-library -swift-version 5 \
  -target arm64-apple-macos14.0 \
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
# Signing. Ad-hoc by default, which makes macOS forget Screen Recording, Accessibility and
# Automation grants on every rebuild. Name a signing identity from your keychain in
# PERCH_SIGN_IDENTITY, or on one line in the file .signing-identity, and the grants stay.
IDENTITY="${PERCH_SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ] && [ -f .signing-identity ]; then
  IDENTITY="$(head -n 1 .signing-identity)"
fi
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP (signed: ${IDENTITY:-ad-hoc})"
