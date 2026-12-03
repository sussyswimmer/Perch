#!/bin/bash
# Builds a copy of Perch for download: dist/Perch.app and dist/Perch.zip.
# It leaves build/Perch.app alone, so the copy you run keeps its permissions.
set -euo pipefail
cd "$(dirname "$0")/.."

PERCH_BUILD_DIR=dist ./build.sh
rm -f dist/Perch.zip
ditto -c -k --keepParent dist/Perch.app dist/Perch.zip
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
echo "Packed dist/Perch.zip (Perch $VERSION, $(du -h dist/Perch.zip | cut -f1 | tr -d ' '))"
shasum -a 256 dist/Perch.zip
