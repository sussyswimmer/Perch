# app: 0.19.0
# os: macos-26
# minutes: 43
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }
start; closewin
section "the menu bar panel"
ICON=$(puppet ax $D 3 | grep -m1 AXMenuExtra | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'); set -- $ICON; IX=$(($1+$3/2)); IY=$(($2+$4/2)); echo "icon at $IX $IY"
panel() { puppet windows Perch | grep -q 'layer 101' || { puppet click $IX $IY; sleep 1.2; }; }
panel; shot mp-open; wins; puppet ax $D 14 | grep -v AXMenu > "$OUT/mp-open.txt"; head -60 "$OUT/mp-open.txt"
for t in "Keep Awake" "Volume Mixer" System Network Disks Power Tools Controls; do panel; puppet clickon "$t" --exact --role AXButton || puppet axpress "$t"; sleep 2.6; shot "mp-$t"; puppet ax $D 16 | grep -vE "AXMenu|Perch panel" > "$OUT/mp-$t.txt"; echo "$t: $(wc -l < "$OUT/mp-$t.txt") lines, no name: $(grep -E 'AXButton|AXSlider|AXCheckBox|AXPopUp|AXTextField' "$OUT/mp-$t.txt" | grep -vE '"|desc=' | wc -l)"; done
for p in "Compress" "Processes" "Ports" "Disk Images" "Colors" "Window Layout"; do panel; puppet clickon "Tools" --exact --role AXButton; sleep 0.8; puppet clickon "$p" --role AXButton; sleep 2.6; shot "mp-page-$p"; puppet ax $D 16 | grep -vE "AXMenu|Perch panel" > "$OUT/mp-page-$p.txt"; puppet windows Perch | grep -q 'layer 101' && { puppet key esc; sleep 0.5; puppet windows Perch | grep -q 'layer 101' && echo "$p: esc goes back" || echo "$p: esc closed the panel"; } || echo "$p: panel gone after the click"; alive || { fail "gone at $p"; start; closewin; }; done
panel; puppet key esc; sleep 0.5; puppet windows Perch | grep -c 'layer 101'
panel; puppet click 400 500; sleep 0.6; echo "after a click elsewhere: $(puppet windows Perch | grep -c 'layer 101')"
panel; puppet clickon "Settings" --role AXButton; sleep 1.2; wins; closewin
section "the short menu"
puppet rclick $IX $IY; sleep 0.9; shot menu; puppet ax $D 6 | grep -A60 AXMenuExtra | grep AXMenuItem | sed -E 's/ id=.*//' | head -60; puppet key esc
puppet click $IX $IY 1 opt; sleep 0.9; shot menu-opt; puppet key esc; sleep 0.3; puppet key esc
item() { puppet rclick $IX $IY; sleep 0.8; puppet axpress "$1" --role AXMenuItem >/dev/null; sleep 1.6; }
item "Edit Dock"; shot menu-edit; item "Edit Dock"; item "Widget Library"; shot menu-library; wins; closewin; puppet key esc
item "What's New"; shot menu-whatsnew; wins; closewin; item "Check for Updates"; sleep 1.5; shot menu-update; wins; puppet key return; sleep 0.5; closewin
item "Perch Dock"; shot menu-dock-off; wins; dockstate; item "Perch Dock"; sleep 1; wins; dockstate; item "Hide System Dock"; sleep 2; dockstate; shot menu-sysdock; item "Hide System Dock"; sleep 2; dockstate
section "Features, each switch"
settings Features; LIMIT=1500 walk flip Features General
crashes; alive || { fail "gone"; start; }
section "kept after a restart"
walk clear before; walk state General Behavior Panel Notices Clipboard "Menu Bar" Tools "Mouse & Keyboard" "Apps & System" Windows > "$OUT/state-1.txt"
SKIP="Use Perch as the dock|Icon in the menu bar|Use the launcher|Menu bar panel" LIMIT=500 walk turn General Behavior Notices Tools "Apps & System"
walk state General Behavior Panel Notices Clipboard "Menu Bar" Tools "Mouse & Keyboard" "Apps & System" Windows > "$OUT/state-2.txt"; restart; sleep 1
walk state General Behavior Panel Notices Clipboard "Menu Bar" Tools "Mouse & Keyboard" "Apps & System" Windows > "$OUT/state-3.txt"
echo "changed by hand: $(diff "$OUT/state-1.txt" "$OUT/state-2.txt" | grep -c '^>')"; echo "lost by the restart:"; diff "$OUT/state-2.txt" "$OUT/state-3.txt"
section "no icon and no dock"
wipe; start; dockstate; walk state General; SKIP="$(walk state General | awk -F' \\| ' '$2=="switch" && $3!="Use Perch as the dock" && $3!="Icon in the menu bar"{print $3}' | paste -sd '|' -)" walk turn General
walk state General; closewin; sleep 1; wins; shot gone-both; dockstate; open -a /Applications/Perch.app; sleep 1.5; wins; restart; wins
section "end"
crashes; quit; dockstate; tail -5 "$OUT/perch-err.log"
