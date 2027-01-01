#!/bin/bash
# Builds Blood/build/Perch.app from the Blood sources. Needs Blood 0.0.30 and Apple Clang 17 or
# later. The signature is ad-hoc: this build is for trying, not for sharing.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Perch.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
blood build app/ --release -o "$APP/Contents/MacOS/Perch"
cp ../Resources/Info.plist "$APP/Contents/Info.plist"
plutil -replace LSMinimumSystemVersion -string 15.0 "$APP/Contents/Info.plist"
for one in AppIcon.icns Carrier WhatsNew Intro Cleaner Licenses; do
  if [ -e "../Resources/$one" ]; then cp -R "../Resources/$one" "$APP/Contents/Resources/$one"; fi
done
codesign --force --sign - "$APP"
echo "Built Blood/$APP (ad-hoc signature)"
