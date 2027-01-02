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
# start WHAT [ARGUMENT...]
start() { local what="${1:-runs}"; shift || true; open -a "$APP" --stdout out/log.txt --stderr out/err.txt --args "$@"; sleep 5; check "$what" pgrep -x Perch; }
stop() { osascript -e 'tell application id "dev.perch.Perch" to quit'; local i; for i in $(seq 1 20); do pgrep -x Perch >/dev/null || return 0; sleep 0.25; done; return 1; }
dockkeys() { for k in autohide autohide-delay orientation; do echo "$k=$(defaults read com.apple.dock $k 2>/dev/null || echo unset)"; done | tr '\n' ' '; }
# until_same SECONDS WHAT: waits until the system Dock has its old values again
until_same() { local i; for i in $(seq 1 "$1"); do [ "$(dockkeys)" = "$BEFORE" ] && { pass "$2 (after ${i}s)"; return; }; sleep 1; done; fail "$2: $(dockkeys)"; }
# allow SERVICE: gives Perch a permission of macOS. This Mac is thrown away after the run.
allow() {
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier, flags) VALUES ('$1', 'dev.perch.Perch', 0, 2, 4, 1, 'UNUSED', 0);" && echo "allowed: $1" || echo "not allowed: $1"
}
at() { puppet center "$1" --role AXButton; }

section tools
git fetch -q --depth 1 origin claude/kind-brahmagupta-osi2jq && git show FETCH_HEAD:.github/app-test/puppet.swift > out/puppet.swift
# An arrow key of a keyboard carries two flags of its own, and macOS gives a hot key with an arrow only then.
sed -i '' 's/e?.flags = f; e?.post/e?.flags = (123...126).contains(code) ? f.union([.maskSecondaryFn, .maskNumericPad]) : f; e?.post/' out/puppet.swift; grep -q maskNumericPad out/puppet.swift || echo 'FAIL the arrow keys have their flags'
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
  above="$((X-10)),$((Y-40)),20,12"; puppet move 400 300; sleep 0.5; screencapture -x -R "$above" out/still.png
  puppet move $((X-4)) "$Y"; sleep 0.2; puppet move "$X" "$Y"; sleep 1; screencapture -x -R "$above" out/grown.png; shot hover
  cmp -s out/still.png out/grown.png && fail "the icon under the pointer grows" || pass "the icon under the pointer grows"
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

section notes
N="$SUP/notes.json"
pad() { puppet windows Perch | grep 'layer 3' | head -1; }
# box LINE: the window's left, top, width and height
box() { sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' <<<"$1"; }
count() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(len(d if isinstance(d,list) else d.get("notes",[])))' "$N" 2>/dev/null || echo 0; }
stop; rm -f "$N"; defaults write dev.perch.Perch launcher.enabled -bool true
start "runs for the notes" --run notes.toggle
W=$(pad); echo "notes: $W"; shot notes
if [ -n "$W" ]; then
  pass "the notes open"
  puppet type "Hello from Blood"; sleep 1.5; shot notes-typed
  grep -q 'Hello from Blood' "$N" && pass "what is typed is saved" || { fail "what is typed is saved"; cat "$N"; }
  [ "$(stat -f %Lp "$N")" = 600 ] && pass "only the user can read the notes" || fail "only the user can read the notes: $(stat -f %Lp "$N")"
  pbcopy </dev/null; puppet key cmd+a; sleep 0.2; puppet key cmd+c; sleep 0.5
  [ "$(pbpaste)" = "Hello from Blood" ] && pass "select all and copy" || fail "select all and copy: '$(pbpaste)'"
  puppet key cmd+z; sleep 1; echo "after undo: $(head -c 300 "$N")"; puppet key cmd+shift+z; sleep 1
  puppet key cmd+n; sleep 0.6; puppet type "Second"; sleep 1.5
  [ "$(count)" = 2 ] && pass "Command-N makes a note" || { fail "Command-N makes a note"; cat "$N"; }
  puppet ax dev.perch.Perch 12 | cut -c1-160 | grep -v '^ *$' | tail -30
  read -r NX NY NW NH <<<"$(box "$W")"
  puppet drag $((NX+NW/2+20)) $((NY+15)) $((NX+NW/2-180)) $((NY+115)) 1.0 0.3; sleep 0.8; V=$(pad); echo "carried: $V"; shot notes-carried
  [ -n "$V" ] && [ "$V" != "$W" ] && pass "the notes move by their header" || fail "the notes move by their header"
  read -r NX NY NW NH <<<"$(box "$V")"
  C=$(puppet center "New Note" --role AXButton || true); echo "new at ${C:-nowhere}"
  [ -n "$C" ] && puppet click $C; sleep 0.6; puppet type "Third"; sleep 1.5
  [ "$(count)" = 3 ] && pass "a button works after that" || { fail "a button works after that"; cat "$N"; }
  puppet click $((NX+60)) $((NY+15)); sleep 1; puppet windows Perch > out/notes-menu.txt; shot notes-menu
  grep -q 'layer 101' out/notes-menu.txt && pass "the list of notes opens" || { fail "the list of notes opens"; cat out/notes-menu.txt; }
  puppet key down down return; sleep 1; shot notes-chosen
  echo "with the notes open:"; sleep 3; T0=$(ps -o time= -p "$(pid)"); sleep 20; echo "$T0 -> $(ps -o time= -p "$(pid)"), now $(ps -o %cpu=,rss= -p "$(pid)")"
  puppet move $((NX+18)) $((NY+15)); sleep 0.3; puppet click $((NX+18)) $((NY+15)); sleep 1; shot notes-closed
  [ -z "$(pad)" ] && pass "the close button closes the notes" || fail "the close button closes the notes: $(pad)"
  check "runs without the notes" pgrep -x Perch
  stop || fail "quits after the notes"
  start "runs for a new note" --run notes.new; U=$(pad); echo "again: $U"
  [ "$(box "$U")" = "$(box "$V")" ] && pass "the notes come back where they were" || fail "the notes come back where they were"
  puppet type "Last words"; sleep 0.2; stop; grep -q 'Last words' "$N" && pass "a quit saves the last words" || { fail "a quit saves the last words"; cat "$N"; }
else fail "the notes open"; puppet windows Perch; cat out/err.txt; fi
defaults delete dev.perch.Perch launcher.enabled
pgrep -x Perch >/dev/null || start "runs after the notes"

. .github/blood-test/features.sh

section "the icon"
# As macOS draws it in lists. It is black and white: a color in it is noise.
cat > out/icon.swift <<'E'
import AppKit
for path in CommandLine.arguments.dropFirst() {
    var colored = 0
    for side in [16, 32] {
        let b = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: b)
        NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        for x in 0..<side { for y in 0..<side {
            guard let c = b.colorAt(x: x, y: y), c.alphaComponent > 0.5 else { continue }
            let parts = [c.redComponent, c.greenComponent, c.blueComponent]
            if parts.max()! - parts.min()! > 0.3 { colored += 1 }
        } }
        try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "out/icon-\(side)-\((path as NSString).lastPathComponent).png"))
    }
    print(colored)
}
E
mkdir -p out/Before.app/Contents/Resources out/Before.app/Contents/MacOS; sed 's/dev\.perch\.Perch/dev.perch.Before/' "$APP/Contents/Info.plist" > out/Before.app/Contents/Info.plist
cp Resources/AppIcon.icns out/Before.app/Contents/Resources/; cp /usr/bin/true out/Before.app/Contents/MacOS/Perch
read -r -d '' NEW OLD <<<"$(swift out/icon.swift "$APP" out/Before.app)"; echo "colored points: ${NEW:-none}, in an app with the icon file as it is: ${OLD:-none}"; rm -rf out/Before.app out/icon.swift
[ "${NEW:-1}" = 0 ] && pass "the icon is black and white at every size" || fail "the icon is black and white at every size"

section "rest and crash"
# Blood takes the number of its threads from the environment, which macOS fills from Info.plist.
[ "$(ps eww -o command= -p "$(pid)" | grep -o 'BLOOD_THREADS=[0-9]*')" = BLOOD_THREADS=48 ] && pass "has threads for all its workers" || fail "has threads for all its workers"
echo "threads at rest: $(($(ps -M -p "$(pid)" | wc -l) - 1))"
ps -o %cpu=,rss= -p "$(pid)"; sleep 15; ps -o %cpu=,rss=,time= -p "$(pid)"
sample Perch 2 -file out/sample.txt >/dev/null 2>&1; sed -n '/Call graph/,/Total number/p' out/sample.txt | cut -c1-150 | head -40
kill -9 "$(pid)"; until_same 20 "a crash puts the system Dock back"
start "runs after a crash"; kill -TERM "$(pid)"; sleep 3
pgrep -x Perch >/dev/null && fail "ends on SIGTERM" || pass "ends on SIGTERM"
until_same 6 "SIGTERM puts the system Dock back"
. .github/blood-test/mouse.sh
. .github/blood-test/notch.sh
. .github/blood-test/launcher.sh
. .github/blood-test/bar.sh
. .github/blood-test/finder.sh
. .github/blood-test/sessions.sh
. .github/blood-test/capture.sh
. .github/blood-test/reach.sh
cat out/log.txt out/err.txt 2>/dev/null | tail -40
git show FETCH_HEAD:.github/app-test/stack.py > out/stack.py
for f in "$HOME"/Library/Logs/DiagnosticReports/Perch*.ips; do [ -f "$f" ] && { fail crash; cp "$f" out/; python3 out/stack.py "$f"; }; done
true
