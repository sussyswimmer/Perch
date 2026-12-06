#!/bin/bash
# Builds the wheel, the part of Perch that opens at the pointer while a file is dragged, as the
# helper app that Perch carries: vendor/Perch Wheel.app. build.sh then puts it in
# Perch.app/Contents/Helpers. Run this again when the wheel's source or Wheel/skin changes.
#
# The wheel's source is the grape repository (github.com/sussyswimmer/grape, Rust), on its
# perch-embed branch, which has the mode with no menu bar icon. This script works on a copy of it
# and never changes the repository. In the copy it:
#   - writes Perch for the app's name in everything a person can read,
#   - puts Perch's look over the windows: Wheel/skin/tokens.css takes the place of the colors, and
#     each other file in Wheel/skin is added to the end of the stylesheet with its name,
#   - builds the app as "Perch Wheel", with Perch's icon.
#
# It needs:
#   - the repository in GRAPE_SRC, by default ../grape, with pnpm install done once,
#   - Rust (rustup) and pnpm,
#   - the wheel's own FFmpeg, ffprobe, bsdtar and PDFium in the repository's
#     apps/desktop/src-tauri/binaries. They are not in git. --sidecars-from <app> takes them out
#     of an app built from a release of that repository, and is needed only the first time.
#
# --stage-only stops after the copy is made, for a look at the windows in a browser.
set -euo pipefail
cd "$(dirname "$0")/.."
PERCH="$PWD"

SRC="${GRAPE_SRC:-../grape}"
FROM=""
STAGE_ONLY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --sidecars-from) FROM="${2:?--sidecars-from needs the path of an app}"; shift 2 ;;
    --stage-only) STAGE_ONLY=1; shift ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

if [ ! -f "$SRC/apps/desktop/src-tauri/tauri.conf.json" ]; then
  echo "There is no grape repository at $SRC. Set GRAPE_SRC to its folder." >&2
  exit 1
fi
SRC="$(cd "$SRC" && pwd)"
if ! grep -q GRAPE_EMBEDDED "$SRC/apps/desktop/src-tauri/src/embedded.rs" 2>/dev/null; then
  echo "The repository at $SRC is not on its perch-embed branch: this wheel would show a menu bar icon of its own." >&2
  exit 1
fi

# The sidecars, for Apple silicon only, as Perch is.
BIN="$SRC/apps/desktop/src-tauri/binaries"
thin() {
  lipo "$1" -thin arm64 -output "$2" 2>/dev/null || cp "$1" "$2"
  codesign --force --sign - "$2"
}
if [ -n "$FROM" ]; then
  mkdir -p "$BIN/macos"
  for NAME in ffmpeg ffprobe bsdtar; do
    thin "$FROM/Contents/MacOS/$NAME" "$BIN/$NAME-aarch64-apple-darwin"
    chmod 755 "$BIN/$NAME-aarch64-apple-darwin"
  done
  thin "$FROM/Contents/Frameworks/libpdfium.dylib" "$BIN/macos/libpdfium.dylib"
fi
for NEED in ffmpeg-aarch64-apple-darwin ffprobe-aarch64-apple-darwin bsdtar-aarch64-apple-darwin macos/libpdfium.dylib; do
  if [ ! -f "$BIN/$NEED" ]; then
    echo "$BIN/$NEED is missing. Run this once with --sidecars-from <an app built from a release of the repository>." >&2
    exit 1
  fi
done
for MODULES in node_modules apps/desktop/node_modules apps/desktop/ui/node_modules; do
  if [ ! -d "$SRC/$MODULES" ]; then
    echo "Run pnpm install in $SRC first." >&2
    exit 1
  fi
done

# The copy. It is in the repository's target folder, which git ignores, and shares that folder's
# compiled dependencies. The JavaScript packages are the repository's own, through links.
STAGE="$SRC/target/perch-wheel"
mkdir -p "$STAGE"
rsync -a --delete --exclude .git --exclude .claude --exclude /target --exclude node_modules --exclude dist "$SRC/" "$STAGE/"
for MODULES in node_modules apps/desktop/node_modules apps/desktop/ui/node_modules; do
  ln -sfn "$SRC/$MODULES" "$STAGE/$MODULES"
done

# The name. Only the whole word changes, so the names in the code (grape_core, GrapeError) stay,
# and so do the lowercase names of files and threads. Nothing a person typed is touched: this is
# the source, not what runs.
find "$STAGE/apps" "$STAGE/crates" -type f \( -name "*.rs" -o -name "*.ts" -o -name "*.html" -o -name "tauri.conf.json" -o -name "Cargo.toml" \) \
  -not -path "*/node_modules/*" -print0 | xargs -0 perl -pi -e 's/\bGrape\b/Perch/g'
UI="$STAGE/apps/desktop/ui"
TAURI="$STAGE/apps/desktop/src-tauri"
# Perch has a settings window of its own, so this one is named for what it sets.
perl -pi -e 's/"Perch Settings"/"Perch Wheel"/' "$TAURI/src/ui_windows.rs"
perl -0pi -e 's/<title>Perch Settings<\/title>/<title>Perch Wheel<\/title>/; s/\s*<svg class="settings-mark".*?<\/svg>//s; s/<h1>Perch<\/h1>/<h1>Wheel<\/h1>/' "$UI/settings.html"
if grep -rn -w Grape "$UI/settings.html" "$UI/src/settings" "$TAURI/src/ui_windows.rs" "$TAURI/tauri.conf.json" | grep -v "\.test\.ts"; then
  echo "The name Grape is still in the lines above." >&2
  exit 1
fi

# The look.
SKIN="$PERCH/Wheel/skin"
cp "$SKIN/tokens.css" "$UI/src/styles/tokens.css"
for SHEET in "$SKIN"/*.css; do
  NAME="$(basename "$SHEET")"
  [ "$NAME" = tokens.css ] && continue
  if [ ! -f "$UI/src/styles/$NAME" ]; then
    echo "Wheel/skin/$NAME has no stylesheet of that name to go on." >&2
    exit 1
  fi
  cat "$SHEET" >> "$UI/src/styles/$NAME"
done

if [ -n "$STAGE_ONLY" ]; then
  echo "The copy is in $STAGE"
  exit 0
fi

export PATH="$HOME/.cargo/bin:$PATH"
export CARGO_TARGET_DIR="$SRC/target"
# The helper keeps its settings under a name of its own, apart from any other copy of the app.
(cd "$STAGE/apps/desktop" && pnpm tauri build --target aarch64-apple-darwin --bundles app --ci \
  --config src-tauri/tauri.pdfium.macos.conf.json \
  --config src-tauri/tauri.sidecars.macos.conf.json \
  --config '{"productName":"Perch Wheel","mainBinaryName":"PerchWheel","identifier":"dev.perch.Perch.wheel"}')

BUILT="$SRC/target/aarch64-apple-darwin/release/bundle/macos/Perch Wheel.app"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$BUILT/Contents/Resources/icon.icns"
  codesign --force --sign - "$BUILT"
fi
codesign --verify --deep --strict "$BUILT"
mkdir -p vendor
if [ -d "vendor/Perch Wheel.app" ]; then
  mv "vendor/Perch Wheel.app" "$STAGE/../perch-wheel-previous-$$.app"
fi
ditto "$BUILT" "vendor/Perch Wheel.app"
echo "The wheel is in vendor/Perch Wheel.app ($(du -sh "vendor/Perch Wheel.app" | cut -f1 | tr -d ' ')). Build Perch to take it in."
