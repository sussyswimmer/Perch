#!/bin/bash
# Packs Perch.app into a disk image whose window shows Perch and the Applications
# folder on a picture in the Perch line style (Scripts/make-dmg-background.swift).
# Scripts/package.sh runs it after the zip; on its own: Scripts/make-dmg.sh [Perch.app] [out.dmg]
# Needs disk access for hdiutil, so run it outside any sandbox, as package.sh is.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${1:-dist/Perch.app}"
OUT="${2:-dist/Perch.dmg}"
WORK=build/dmg
if [ ! -d "$APP" ]; then
  echo "No app at $APP. Run Scripts/package.sh first." >&2
  exit 1
fi

# The picture.
mkdir -p "$WORK/src"
cp Scripts/make-dmg-background.swift "$WORK/src/main.swift"
swiftc -O -module-cache-path "$WORK/ModuleCache" -target arm64-apple-macos14.0 \
  "$WORK/src/main.swift" -o "$WORK/make-dmg-background"
"$WORK/make-dmg-background" "$WORK/art" ${DMG_ART_FLAGS:-}

# dmgbuild writes the window's layout into the image itself, without scripting Finder.
if [ ! -x "$WORK/venv/bin/dmgbuild" ]; then
  python3 -m venv "$WORK/venv"
  "$WORK/venv/bin/pip" install --quiet "dmgbuild==2.0.0"
fi
rm -f "$OUT"
"$WORK/venv/bin/dmgbuild" -s Scripts/dmg-settings.py \
  -D app="$APP" -D background="$WORK/art/background.png" -D layout="$WORK/art/layout.json" \
  -D icon=Resources/AppIcon.icns ${DMG_BUILD_FLAGS:-} Perch "$OUT"
echo "Packed $OUT ($(du -h "$OUT" | cut -f1 | tr -d ' '))"
shasum -a 256 "$OUT"
