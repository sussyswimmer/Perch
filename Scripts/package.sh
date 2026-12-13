#!/bin/bash
# Builds a copy of Perch for download: dist/Perch.app, dist/Perch.zip (for the updater) and
# dist/Perch.dmg (for the download page, Scripts/make-dmg.sh).
# It leaves /Applications/Perch.app and build/ alone, so the copy you run keeps its permissions.
set -euo pipefail
cd "$(dirname "$0")/.."

# Dictation needs its helper in the app. Scripts/listen.sh builds it.
if [ ! -f vendor/PerchListen ]; then echo "vendor/PerchListen is missing: run Scripts/listen.sh first"; exit 1; fi
PERCH_BUILD_DIR=dist ./build.sh
# An installed Perch takes an update only when it is signed with the same certificate as itself
# (Sources/Perch/Updates.swift). Every copy would refuse an ad-hoc build, so none is packed.
requirement() { codesign -d -r- "$1" 2>/dev/null | sed -n 's/^designated => //p'; }
SIGNER="$(requirement dist/Perch.app)"
if [[ "$SIGNER" != *"certificate leaf"* ]]; then
  echo "dist/Perch.app is not signed with a certificate, so no installed Perch would accept it as an update." >&2
  echo "Run Scripts/signing.sh once (or set PERCH_SIGN_IDENTITY) and package again." >&2
  exit 1
fi
# A new certificate locks out every copy already out there, so the signer must match the installed one.
if [ -d /Applications/Perch.app ] && [ "$(requirement /Applications/Perch.app)" != "$SIGNER" ]; then
  echo "dist/Perch.app is signed by another certificate than /Applications/Perch.app." >&2
  echo "Copies signed by the old one would refuse this update. Sign with the same identity." >&2
  exit 1
fi
rm -f dist/Perch.zip
ditto -c -k --keepParent dist/Perch.app dist/Perch.zip
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
echo "Packed dist/Perch.zip (Perch $VERSION, $(du -h dist/Perch.zip | cut -f1 | tr -d ' '))"
shasum -a 256 dist/Perch.zip
# The disk image the download page links to. The updater keeps using Perch.zip.
Scripts/make-dmg.sh dist/Perch.app dist/Perch.dmg
# Installed copies compare the tag with their own version, so the tag is v + CFBundleShortVersionString.
# Both assets go up: the page links releases/latest/download/Perch.dmg.
echo "Publish: gh release create v$VERSION dist/Perch.zip dist/Perch.dmg --title \"Perch $VERSION\" --notes-file <notes.md>"
