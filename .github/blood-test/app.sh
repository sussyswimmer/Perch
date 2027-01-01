#!/bin/bash
# Temporary: uses the Blood build of Perch on a throwaway GitHub Mac and says what works.
# PASS and FAIL lines are the result; the pictures in out/ show the rest.
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only for a GitHub Mac"; exit 1; }
export PATH="$PWD/bin:$PATH"
mkdir -p out bin; OUT=$PWD/out
APP="$PWD/Blood/build/Perch.app"; SUP="$HOME/Library/Application Support/Perch"; L="$SUP/layout.json"
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; }
check() { local what="$1"; shift; if "$@" >/dev/null 2>&1; then pass "$what"; else fail "$what"; fi; }
section() { echo; echo "=== $* ($(date +%T))"; }
shot() { perl -e 'alarm 15; exec @ARGV' screencapture -x "out/$1.png" && sips -Z 1600 "out/$1.png" >/dev/null; }
pid() { pgrep -x Perch | head -1; }
start() { open -a "$APP" --stdout out/log.txt --stderr out/err.txt; sleep 5; check "${1:-runs}" pgrep -x Perch; }
dockkeys() { for k in autohide autohide-delay orientation; do echo "$k=$(defaults read com.apple.dock $k 2>/dev/null || echo unset)"; done | tr '\n' ' '; }
# until_same SECONDS WHAT: waits until the system Dock has its old values again
until_same() { local i; for i in $(seq 1 "$1"); do [ "$(dockkeys)" = "$BEFORE" ] && { pass "$2 (after ${i}s)"; return; }; sleep 1; done; fail "$2: $(dockkeys)"; }
at() { puppet center "$1" --role AXButton; }

section tools
git fetch -q --depth 1 origin claude/kind-brahmagupta-osi2jq && git show FETCH_HEAD:.github/app-test/puppet.swift > out/puppet.swift
swiftc -O out/puppet.swift -o bin/puppet 2>&1 | grep -A4 error:; rm -f out/puppet.swift
puppet mode 1920 1080 || puppet mode 1440 900; sleep 1; puppet screens

section start
BEFORE=$(dockkeys); echo "before: $BEFORE"
start; shot first
echo "while running: $(dockkeys)"
[ "$(dockkeys)" != "$BEFORE" ] && pass "the system Dock is put away" || fail "the system Dock is untouched"
head -c 900 "$L"; echo; defaults read dev.perch.Perch || true
puppet windows Perch; puppet ax dev.perch.Perch 12 | cut -c1-200 | head -60

section pointer
open -a TextEdit; sleep 3; open -a Finder; sleep 1
S=$(at Safari || at "Launchpad" || true); echo "Safari at ${S:-nowhere}"
if [ -n "$S" ]; then
  read -r X Y <<<"$S"
  puppet move $((X-4)) "$Y"; sleep 0.2; puppet move "$X" "$Y"; sleep 1; shot hover
  # The window turns away from the mouse above the bar, and must still hear that the pointer left.
  for d in 30 60 120 300; do puppet move "$X" $((Y-d)); sleep 0.1; done; sleep 0.6; shot left
  puppet move "$X" "$Y"; sleep 0.5
  puppet rclick "$X" "$Y"; sleep 1.2; puppet windows Perch > out/menu.txt; shot menu; puppet key esc; sleep 0.6
  # An open menu is a window of the app it belongs to, on the level of menus.
  grep -q 'layer 101' out/menu.txt && pass "a right click opens Perch's menu" || { fail "a right click opens Perch's menu"; cat out/menu.txt; }
  check "runs after a menu" pgrep -x Perch
  puppet click "$X" "$Y"; for i in $(seq 1 20); do pgrep -x Safari >/dev/null && break; sleep 0.5; done
  check "a click opens the app" pgrep -x Safari
  sleep 3; shot opened
  # Above the bar the dock's window is clear. A click there belongs to what is below.
  W=$(puppet windows Perch | grep 'layer 20' | head -1); echo "window: $W"; puppet windows Safari
  read -r WX WY WW WH <<<"$(sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' <<<"$W")"
  open -a Finder; sleep 1; echo "front before: $(puppet front)"; puppet click $((WX+WW/2)) $((WY+10)); sleep 1; shot through
  F=$(puppet front); echo "front after a click above the bar: $F"
  [ "$F" = Safari ] && pass "clicks above the bar go through" || fail "clicks above the bar go through"
  # Back from the clear part, without leaving the window's rectangle in between.
  for d in 60 40 20 0; do puppet move "$X" $((Y-d)); sleep 0.05; done; sleep 0.8; shot back
  osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; sleep 1
  cp "$L" out/before-drag.json; puppet drag "$X" "$Y" $((X+190)) "$Y" 1.2 0.6; sleep 1.5; shot dragged
  cmp -s "$L" out/before-drag.json && fail "a drag changes the order" || pass "a drag changes the order"
  puppet key esc; sleep 0.4
  # From another app, while the dock's window is turned away.
  mkdir -p "$HOME/probe/Box"; open "$HOME/probe"; sleep 2; puppet windows Finder
  B=$(AXAPP=com.apple.finder puppet center Box --exact || true); echo "folder at ${B:-nowhere}"; cp "$L" out/before-drop.json
  if [ -n "$B" ]; then puppet drag $B $((X+30)) "$Y" 1.5 0.8; sleep 2; shot dropped; fi
  puppet click "$X" "$Y"; sleep 1; puppet move 400 300; sleep 0.5
  echo "after the drop: $(puppet front)"; puppet windows Perch
  grep -q 'probe' "$L" && pass "a folder from Finder drops on the dock" || { fail "a folder from Finder drops on the dock"; head -c 1500 "$L"; }
fi
section "hiding itself"
defaults write dev.perch.Perch autohide -bool true
osascript -e 'tell application id "dev.perch.Perch" to quit'; sleep 2
pgrep -x Perch >/dev/null && fail "quits" || pass "quits"
until_same 6 "a quit puts the system Dock back"
start "runs again"; puppet move 400 300; sleep 2; puppet windows Perch; shot hidden
H=$(puppet screens | sed -nE 's/^[^(]*\(([^)]*)\).*/\1/p' | head -1 | awk -F', ' '{print int($4)}'); echo "screen height ${H:-unknown}"
puppet move 960 $((${H:-1080}-1)); sleep 1.5; shot shown; puppet windows Perch
defaults delete dev.perch.Perch autohide

section "rest and crash"
ps -o %cpu=,rss= -p "$(pid)"; sleep 15; ps -o %cpu=,rss=,time= -p "$(pid)"
sample Perch 2 -file out/sample.txt >/dev/null 2>&1; sed -n '/Call graph/,/Total number/p' out/sample.txt | cut -c1-150 | head -40
kill -9 "$(pid)"; until_same 20 "a crash puts the system Dock back"
start "runs after a crash"; kill -TERM "$(pid)"; sleep 3
pgrep -x Perch >/dev/null && fail "ends on SIGTERM" || pass "ends on SIGTERM"
until_same 6 "SIGTERM puts the system Dock back"
cat out/log.txt out/err.txt 2>/dev/null | tail -40
git show FETCH_HEAD:.github/app-test/stack.py > out/stack.py
for f in "$HOME"/Library/Logs/DiagnosticReports/Perch*.ips; do [ -f "$f" ] && { fail crash; cp "$f" out/; python3 out/stack.py "$f"; }; done
true
