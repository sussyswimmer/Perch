#!/bin/bash
# Temporary: uses the Blood build of Perch on a throwaway GitHub Mac and says what works. This is the first of three
# parts; more.sh and last.sh run on Macs of their own. PASS and FAIL lines are the result; the pictures in out/ show the rest.
. .github/blood-test/common.sh
# First, as the other sections start with a license in place and the first run behind them.
. .github/blood-test/arrive.sh

section start
echo "before: $BEFORE"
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
  # Above the icon there is only room for its name, also when the icon grew. mouse.sh has the same with the usual motion.
  above="$((X-10)),$((Y-70)),20,20"; CALM=$(less_motion); echo "less motion: $CALM"
  puppet move 400 300; sleep 0.5; screencapture -x -R "$above" out/still.png; A=$(icon_width "$X" "$Y")
  puppet move $((X-4)) "$Y"; sleep 0.2; puppet move "$X" "$Y"; sleep 1; screencapture -x -R "$above" out/grown.png; B=$(icon_width "$X" "$Y"); shot hover
  cmp -s out/still.png out/grown.png && fail "the name stands over the icon under the pointer" || pass "the name stands over the icon under the pointer"
  if [ "$CALM" = true ]; then
    wider "$A" "$B" 1 && pass "with less motion the icon under the pointer keeps its size" || fail "with less motion the icon under the pointer keeps its size"
  else
    wider "$A" "$B" 1.3 && pass "the icon under the pointer grows" || fail "the icon under the pointer grows"
  fi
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
  shut Safari
  cp "$L" out/before-drag.json; puppet drag "$X" "$Y" $((X+190)) "$Y" 1.2 0.6; sleep 1.5; shot dragged
  order() { python3 -c 'import json,sys; print("\n".join(t["id"] for t in json.load(open(sys.argv[1]))["spaces"][0]["tiles"]))' "$1" 2>/dev/null; }
  A=$(order out/before-drag.json); B=$(order "$L")
  [ -n "$B" ] && [ "$A" != "$B" ] && [ "$(sort <<<"$A")" = "$(sort <<<"$B")" ] && pass "a drag changes the order" || { fail "a drag changes the order"; echo "before: $A, after: $B" | tr '\n' ' '; echo; }
  puppet key esc; sleep 0.4
  # From another app, while the dock's window is turned away.
  mkdir -p "$HOME/probe/Box"; open "$HOME/probe"; sleep 2; puppet windows Finder
  B=$(AXAPP=com.apple.finder puppet center Box --exact || true); echo "folder at ${B:-nowhere}"; cp "$L" out/before-drop.json
  if [ -n "$B" ]; then
    echo "front before the drop: $(puppet front)"; puppet drag $B $((X+30)) "$Y" 1.5 0.8; echo "front right after the drop: $(puppet front)"; sleep 2; shot dropped
  fi
  puppet click "$X" "$Y"; sleep 1; puppet move 400 300; sleep 0.5
  echo "after the drop: $(puppet front)"; puppet windows Perch
  grep -q 'probe' "$L" && pass "a folder from Finder drops on the dock" || { fail "a folder from Finder drops on the dock"; head -c 1500 "$L"; }
  # Perch is in front after a drop, and nothing in it asks for that. Here the same is done with a panel that has nothing
  # of Perch: when that one is in front too, macOS does it to every panel, and so to the Swift app's.
  cat > out/bare.swift <<'E'
import AppKit
final class Spot: NSView {
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { print("the bare panel has it"); fflush(stdout); return true }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let panel = NSPanel(contentRect: NSRect(x: 1600, y: 300, width: 200, height: 120), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
panel.isFloatingPanel = true
panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
panel.hidesOnDeactivate = false
panel.becomesKeyOnlyIfNeeded = true
let spot = Spot()
spot.registerForDraggedTypes([.fileURL])
panel.contentView = spot
panel.backgroundColor = .darkGray
panel.orderFrontRegardless()
DispatchQueue.main.asyncAfter(deadline: .now() + 40) { exit(0) }
app.run()
E
  swiftc -O out/bare.swift -o bin/bare 2>&1 | grep -A4 error:; rm -f out/bare.swift
  if [ -x bin/bare ]; then
    bin/bare & BARE=$!; open "$HOME/probe"; sleep 3; B=$(AXAPP=com.apple.finder puppet center Box --exact || true)
    echo "front before a drop on the bare panel: $(puppet front)"; [ -z "$B" ] || puppet drag $B 1700 720 1.5 0.8
    sleep 1; echo "front after it: $(puppet front)"; kill "$BARE" 2>/dev/null; wait "$BARE" 2>/dev/null; rm -f bin/bare
  fi
else fail "an app is on the bar"; fi
section "hiding itself"
pgrep -x Perch >/dev/null || fail "runs until it is told to quit"
defaults write dev.perch.Perch autohide -bool true
osascript -e 'tell application id "dev.perch.Perch" to quit'; sleep 2
pgrep -x Perch >/dev/null && fail "quits" || pass "quits"
until_same 6 "a quit puts the system Dock back"
start "runs again"; puppet move 400 300; sleep 2; puppet windows Perch; shot hidden
H=$(puppet screens | sed -nE 's/^[^(]*\(([^)]*)\).*/\1/p' | head -1 | awk -F', ' '{print int($4)}'); echo "screen height ${H:-unknown}"
puppet move 960 $((${H:-1080}-1)); sleep 1.5; shot shown; puppet windows Perch
defaults delete dev.perch.Perch autohide

section "room under the title bar"
# Windows of SwiftUI with the sizes of Perch's Swift: the license window and the inspector of the build leave as much
# room above their content as these do. The other lines are only told: there the build goes by what the Swift means.
swiftc -O .github/blood-test/swiftui.swift -o bin/swiftui 2>&1 | grep -A4 error:
if [ -x bin/swiftui ]; then
  bin/swiftui > out/swiftui.txt 2>&1; cat out/swiftui.txt
  for one in "license 62 347" "inspector 46 328"; do
    grep -qx "$one" out/swiftui.txt && pass "SwiftUI leaves the room that Perch leaves: $one" || fail "SwiftUI leaves the room that Perch leaves: $one, not $(grep "^${one%% *} " out/swiftui.txt)"
  done
  rm -f bin/swiftui
else fail "the tool that measures SwiftUI is built"; fi

section notes
N="$SUP/notes.json"
pad() { puppet windows Perch | grep 'layer 3' | head -1; }
count() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(len(d if isinstance(d,list) else d.get("notes",[])))' "$N" 2>/dev/null || echo 0; }
stop; rm -f "$N"; defaults write dev.perch.Perch launcher.enabled -bool true
start "runs for the notes" --run notes.toggle
W=$(pad); echo "notes: $W"; shot notes
if [ -n "$W" ]; then
  pass "the notes open"
  puppet type "Hello from Blood"; sleep 1.5; shot notes-typed
  grep -q 'Hello from Blood' "$N" && pass "what is typed is saved" || { fail "what is typed is saved"; cat "$N"; }
  [ "$(stat -f %Lp "$N")" = 600 ] && pass "only the user can read the notes" || fail "only the user can read the notes: $(stat -f %Lp "$N")"
  # A strip at the right edge of the text, where the track of a scroll bar would be, and the one left of it.
  read -r NX NY NW NH <<<"$(box "$W")"
  screencapture -x -R$((NX+NW-28)),$((NY+80)),18,$((NH-120)) bin/edge.png; screencapture -x -R$((NX+NW-60)),$((NY+80)),18,$((NH-120)) bin/beside.png
  python3 .github/blood-test/pixels.py same bin/edge.png bin/beside.png 1 0 0 18 $((NH-120)) && pass "a short note has no scroll bar" || fail "a short note has no scroll bar"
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
  # A click on what Perch draws takes the keys from the text, and the notes have to give them back.
  grep -q 'Third' "$N" && pass "what is typed after the plus goes into the new note" || { fail "what is typed after the plus goes into the new note"; cat "$N"; }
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
# As macOS draws it in lists. It is black and white: a color in it is noise. Its ground is a dark grey, 23 of 255, and a
# darker rim round the bird comes from making a small size out of a larger one. Next to it stands an app with the icon
# file as it is, which has to be the icon and not the empty page that macOS shows for what it cannot find.
cat > out/icon.swift <<'E'
import AppKit
for path in CommandLine.arguments.dropFirst() {
    var colored = 0, black = 0, page = true
    for side in [16, 32] {
        let b = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: b)
        NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        let none = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: none)
        NSWorkspace.shared.icon(forFile: "/there/is/nothing/here").draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        for x in 0..<side { for y in 0..<side {
            guard let c = b.colorAt(x: x, y: y) else { continue }
            if let n = none.colorAt(x: x, y: y), abs(n.alphaComponent - c.alphaComponent) > 0.1 || (c.alphaComponent > 0.5 && abs(n.redComponent - c.redComponent) > 0.1) { page = false }
            guard c.alphaComponent > 0.5 else { continue }
            let parts = [c.redComponent, c.greenComponent, c.blueComponent]
            if parts.max()! - parts.min()! > 0.3 { colored += 1 }
            if c.alphaComponent > 0.9 && parts.max()! < 0.05 { black += 1 }
        } }
        try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "out/icon-\(side)-\((path as NSString).lastPathComponent).png"))
    }
    print(colored, black, page ? "page" : "icon")
}
E
mkdir -p out/Before.app/Contents/Resources out/Before.app/Contents/MacOS; sed 's/dev\.perch\.Perch/dev.perch.Before/' "$APP/Contents/Info.plist" > out/Before.app/Contents/Info.plist
cp Resources/AppIcon.icns out/Before.app/Contents/Resources/; cp /usr/bin/true out/Before.app/Contents/MacOS/Perch
read -r -d '' NEW RIM SHOWN OLD ALSO OTHER <<<"$(swift out/icon.swift "$APP" "$PWD/out/Before.app")"; rm -rf out/Before.app out/icon.swift
echo "colored points: ${NEW:-none}, black ones: ${RIM:-none}, macOS shows the ${SHOWN:-none}; in an app with the icon file as it is: ${OLD:-none}, ${ALSO:-none}, the ${OTHER:-none}"
python3 -c 'import struct; b = open("'"$APP"'/Contents/Resources/AppIcon.icns", "rb").read(); at, kinds = 8, []
while at + 8 <= len(b): kinds.append(b[at:at + 4].decode()); at += struct.unpack(">I", b[at + 4:at + 8])[0]
print("the icon file holds", *kinds)'
[ "${SHOWN:-page}" = icon ] && [ "${NEW:-1}" = 0 ] && pass "the icon is black and white at every size" || fail "the icon is black and white at every size"
[ "${SHOWN:-page}" = icon ] && [ "${RIM:-1}" = 0 ] && pass "the bird and the perch of the small icon stand apart" || fail "the bird and the perch of the small icon stand apart: ${RIM:-no} black points"
[ "${OTHER:-page}" = icon ] || fail "the app to compare the icon with has its icon"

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
finish
