#!/bin/bash
# Puts Perch in /Applications and keeps that one copy up to date. Run it after any change:
# it builds when the source is newer than the last build, quits the running Perch, replaces
# /Applications/Perch.app and opens it. No second copy stays behind in build/, so macOS has
# only one Perch to open.
#   --build     build even when nothing changed
#   --no-open   do not open Perch at the end
# PERCH_INSTALL_DIR names another folder than /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

FORCE=0
OPEN=1
for ARG in "$@"; do
  case "$ARG" in
    --build) FORCE=1 ;;
    --no-open) OPEN=0 ;;
    *) echo "Unknown option: $ARG" >&2; exit 2 ;;
  esac
done

TARGET="${PERCH_INSTALL_DIR:-/Applications}/Perch.app"
STAGED="build/Perch.app"
# The newest build is the one waiting in build/, or else the one already installed.
NEWEST="$TARGET/Contents/MacOS/Perch"
if [ -d "$STAGED" ]; then NEWEST="$STAGED/Contents/MacOS/Perch"; fi

BUILD=$FORCE
if [ ! -f "$NEWEST" ]; then
  BUILD=1
elif [ -n "$(find Sources Resources build.sh $([ -d vendor ] && echo vendor) -newer "$NEWEST" -print -quit)" ]; then
  BUILD=1
fi
if [ "$BUILD" = 1 ]; then ./build.sh; fi

if [ ! -d "$STAGED" ]; then
  echo "Perch in $TARGET is already the newest build."
  if [ "$OPEN" = 1 ]; then open "$TARGET"; fi
  exit 0
fi
codesign --verify --deep "$STAGED"

# macOS keeps each grant with the signature it was given to. When the new build is signed
# differently from the installed one, the old grants match nothing: System Settings would still
# show Perch switched on while macOS refuses it. Those grants go further down, so macOS asks again.
requirement() { codesign -d -r- "$1" 2>/dev/null | sed -n 's/^designated => //p'; }
STALE=0
if [ -d "$TARGET" ] && [ "$(requirement "$TARGET")" != "$(requirement "$STAGED")" ]; then STALE=1; fi

# Perch quits the normal way, so it puts the system Dock back before the new copy starts. An
# assistant such as Claude Code keeps a `Perch --mcp` of its own, which is no dock and may stay.
running() {
  local pid
  for pid in $(pgrep -x Perch); do
    case "$(ps -o args= -p "$pid")" in *" --mcp" | "") ;; *) return 0 ;; esac
  done
  return 1
}
if running; then
  osascript -e 'quit app id "dev.perch.Perch"' >/dev/null 2>&1 || true
  for _ in $(seq 1 50); do
    running || break
    sleep 0.2
  done
  if running; then
    echo "Perch is still running. Quit it, then run this again." >&2
    exit 1
  fi
fi

# The old copy waits in build/ under a name that is not an app, and goes only when the new one is in place.
mkdir -p "$(dirname "$TARGET")"
PREVIOUS="build/Perch-previous"
rm -rf "$PREVIOUS"
if [ -d "$TARGET" ]; then mv "$TARGET" "$PREVIOUS"; fi
if mv "$STAGED" "$TARGET" 2>/dev/null || ditto "$STAGED" "$TARGET"; then
  rm -rf "$PREVIOUS" "$STAGED"
else
  rm -rf "$TARGET"
  if [ -d "$PREVIOUS" ]; then mv "$PREVIOUS" "$TARGET"; fi
  echo "Could not put Perch in $TARGET. The copy that was there is back." >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$TARGET/Contents/Info.plist")"
echo "Perch $VERSION is in $TARGET"
SIGNED="$(codesign -dv "$TARGET" 2>&1 || true)"
if [ "$STALE" = 1 ]; then
  tccutil reset All dev.perch.Perch >/dev/null 2>&1 || true
  echo "The signature changed, so the old grants are gone. Allow Perch again in System Settings > Privacy & Security."
fi
if [[ "$SIGNED" == *"Signature=adhoc"* ]]; then
  echo "This build is signed ad-hoc, so this happens on every build. Run Scripts/signing.sh once and the grants stay."
fi
if [ "$OPEN" = 1 ]; then open "$TARGET"; fi
