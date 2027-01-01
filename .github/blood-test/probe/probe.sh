#!/bin/bash
# Temporary: why the bar hears no mouse moves on a real Mac. First a plain panel, then Perch.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only for a GitHub Mac"; exit 1; }
export PATH="$PWD/bin:$PATH"; mkdir -p out bin; D=.github/blood-test/probe
git fetch -q --depth 1 origin claude/kind-brahmagupta-osi2jq && git show FETCH_HEAD:.github/app-test/puppet.swift > out/puppet.swift
swiftc -O out/puppet.swift -o bin/puppet 2>&1 | grep -A4 error:; rm -f out/puppet.swift
clang -fobjc-arc -framework AppKit -o bin/panel $D/panel.m 2>&1 | grep -A4 error:
clang -dynamiclib -fobjc-arc -framework AppKit -o bin/recorder.dylib $D/recorder.m 2>&1 | grep -A4 error:
sw_vers -productVersion; puppet mode 1920 1080 || puppet mode 1440 900; sleep 1; puppet screens
sum() { grep -o 'type [0-9]* window [0-9-]*\|view [a-z]*\|turned.*' "$1" | sort | uniq -c; }
mark() { python3 -c 'import time; print("   %.3f %s" % (time.clock_gettime(time.CLOCK_UPTIME_RAW), "'"$1"'"))'; }
# onto FILE X Y: comes to a place, rests, moves a little, clicks, leaves
onto() { mark "coming"; puppet move "$1" "$2"; sleep 0.5; mark "moving on it"; puppet move $(($1+40)) "$2"; sleep 0.5; puppet move "$1" "$2"; sleep 1.5; shotto "$3"; mark "click"; puppet click "$1" "$2"; sleep 0.5; puppet move $(($1+20)) "$2"; sleep 1; mark "leaving"; puppet move 400 300; sleep 0.7; }
shotto() { perl -e 'alarm 15; exec @ARGV' screencapture -x "out/$1.png" && sips -Z 1600 "out/$1.png" >/dev/null; }
open -a TextEdit; sleep 2; open -a Finder; sleep 1; puppet move 400 300
for m in plain turned nets; do
  echo; echo "=== panel $m"; panel $m 700 500 300 100 "out/panel-$m.txt" & sleep 1.5; onto 800 550 "panel-$m"; wait; sum "out/panel-$m.txt"
done
APP="$PWD/Blood/build/Perch.app"; [ -x "$APP/Contents/MacOS/Perch" ] || { echo "Perch was not built, so only the panels were asked"; exit 1; }
echo; echo "=== Perch, as it comes"; rm -rf "$HOME/Library/Application Support/Perch"; defaults delete dev.perch.Perch 2>/dev/null
PERCH_TRACE="$PWD/out/perch.txt" DYLD_INSERT_LIBRARIES="$PWD/bin/recorder.dylib" "$APP/Contents/MacOS/Perch" > out/log.txt 2>&1 & sleep 7
puppet windows Perch; P=$(puppet center Safari --role AXButton || echo "960 1034"); echo "Safari at $P"; read -r X Y <<<"$P"
onto "$X" "$Y" perch; sum out/perch.txt; grep -v 'type ' out/perch.txt | cut -c1-220 | head -60
osascript -e 'tell application id "dev.perch.Perch" to quit'; sleep 2; pgrep -x Perch && pkill -x Perch; true
