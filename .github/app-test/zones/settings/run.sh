# app: 0.19.0
# os: macos-26
# minutes: 43
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }
start
defaults write com.apple.CrashReporter DialogType none
up() { alive || { fail "gone during $1"; crashes; start; }; walk clear "$1" >/dev/null; }
section "each switch"
for p in Cleaner Behavior Appearance Apps Icons Widgets Spaces Panel Notices Clipboard "Now Playing" Focus Daylight Windows Launcher Dictation Swoop Screenshots Finder Shortcuts "Mouse & Keyboard" Sound "Apps & System" "Menu Bar" Tools Calculator Wheel Carrier Portal; do LIMIT=300 walk flip "$p"; up "$p"; done
section "each slider and menu"
LIMIT=500 walk values Behavior Appearance Widgets Spaces Panel "Now Playing" Focus Daylight Windows Launcher Dictation Swoop Screenshots Finder "Mouse & Keyboard" Sound "Apps & System" "Menu Bar" Tools Calculator Wheel Portal; up values
section "each button"
for p in General Cleaner Appearance Icons Widgets Spaces Panel Clipboard "Now Playing" Focus Daylight Windows Launcher Dictation Swoop Screenshots Finder Shortcuts Sound "Menu Bar" Tools Calculator Wheel Carrier Portal Permissions; do LIMIT=150 walk buttons "$p"; up "$p"; done
section "end"
dockstate; quit; dockstate; crashes; tail -20 "$OUT/perch-err.log"
