# app: 0.19.0
# os: macos-26
# minutes: 45
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }
start
defaults write com.apple.CrashReporter DialogType none
up() { alive || { fail "gone during $1"; crashes; start; }; walk clear "$1" >/dev/null; }
section "the pages of the menu bar panel"
walk clear start >/dev/null
ICON=$(puppet ax $D 3 | grep -m1 AXMenuExtra | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'); set -- $ICON; IX=$(($1+$3/2)); IY=$(($2+$4/2))
panel() { puppet windows Perch | grep -q 'layer 101' || { puppet click $IX $IY; sleep 1.2; }; }
for tp in "System:Processes" "Network:Ports" "Disks:Disk Images"; do panel; puppet clickon "${tp%%:*}" --exact --role AXButton; sleep 1; puppet clickon "${tp#*:}" --role AXButton; sleep 2.6; shot "mp-page-${tp#*:}"; puppet ax $D 16 | grep -vE "AXMenu|Perch panel" | grep -A60 '360x' | grep -vE '52x52' > "$OUT/mp-page-${tp#*:}.txt"; puppet key esc; sleep 0.5; puppet key esc; sleep 0.5; done
puppet rclick $IX $IY; sleep 1; puppet axpress "Widget Library…" --role AXMenuItem; sleep 3; shot menu-library; wins; walk clear lib
section "each switch"
for p in Cleaner Behavior Appearance Apps Icons Widgets Spaces Panel Notices Clipboard "Now Playing" Focus Daylight Windows Launcher Dictation Swoop Screenshots Finder Shortcuts "Mouse & Keyboard" Sound "Apps & System" "Menu Bar" Tools Calculator Wheel Carrier Portal; do LIMIT=300 walk flip "$p"; up "$p"; done
section "each slider and menu"
LIMIT=500 walk values Behavior Appearance Widgets Spaces Panel "Now Playing" Focus Daylight Windows Launcher Dictation Swoop Screenshots Finder "Mouse & Keyboard" Sound "Apps & System" "Menu Bar" Tools Calculator Wheel Portal; up values
section "each button"
for p in General Cleaner Appearance Icons Widgets Spaces Panel Clipboard "Now Playing" Focus Daylight Windows Launcher Dictation Swoop Screenshots Finder Shortcuts Sound "Menu Bar" Tools Calculator Wheel Carrier Portal Permissions; do LIMIT=150 walk buttons "$p"; up "$p"; done
section "Features, each switch once, then a restart"
walk clear before; walk state Features > "$OUT/f-1.txt"
SKIP="Perch dock|Icon in the menu bar|Notch panel|Launcher" LIMIT=700 walk turn Features; crashes; alive || { fail "gone in Features"; start; }
walk state Features Behavior Notices Clipboard Finder "Mouse & Keyboard" Sound Tools > "$OUT/f-2.txt"; restart; sleep 1.5; walk state Features Behavior Notices Clipboard Finder "Mouse & Keyboard" Sound Tools > "$OUT/f-3.txt"
echo "changed by hand: $(diff "$OUT/f-1.txt" "$OUT/f-2.txt" | grep -c '^> Features')"; echo "lost by the restart:"; diff "$OUT/f-2.txt" "$OUT/f-3.txt"
section "end"
dockstate; quit; dockstate; crashes; tail -20 "$OUT/perch-err.log"
