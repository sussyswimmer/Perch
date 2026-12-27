# app: b043cd5edb730c5185279456b76b9675cf50b840
# os: macos-15
# minutes: 25
# Questions of macOS about the screen: how many stand at once. And the size of a window dragged away from its half.
BEGAN=$(date +%s); time_left() { [ $(($(date +%s) - BEGAN)) -lt 1320 ] || { echo "NO TIME LEFT for: ${NOW:-the rest}"; return 1; }; }
source .github/app-test/zones/proof-ask/common.sh; source $Z/judge.sh; source $Z/ask.sh
for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = bottomRight ] && KEY[$i]=39; done
shut() { local i; for i in 1 2 3; do [ "$(puppet front)" = Perch ] && { puppet key cmd+w; sleep 0.4; }; sleep 0.2; done; }
still() { osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion' 2>&1; }
defaults write com.apple.universalaccess reduceMotion -bool false
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
REF=$(git -C src rev-parse --short=7 HEAD); echo "this is $REF"; sw_vers -productVersion
SPOTS=$(for h in /Applications/Perch.app/Contents/MacOS/Perch /Applications/Perch.app/Contents/Helpers/*.app/Contents/MacOS/* /Applications/Perch.app/Contents/Helpers/*; do [ -f "$h" ] && echo "$(basename "$h"): $(nm -u "$h" 2>/dev/null | grep -cE 'SCShareableContent|SCScreenshotManager|SCStream|CGWindowListCreateImage|CGDisplayCreateImage')"; done); echo "names of screen pictures in each program: $SPOTS" | tr '\n' ' '; echo
( sudo log stream --level debug --style compact --predicate 'process == "replayd" AND (eventMessage CONTAINS "SCAlert" OR eventMessage CONTAINS "acknowledge" OR eventMessage CONTAINS "captureScreenshot:")' 2>/dev/null | awk '{ print substr($0, 1, 260); fflush() }' > "$OUT/replayd.log" ) &
tilekeys; python3 - "$SUP/shortcuts.json" <<'P'
import sys, json
l = json.load(open(sys.argv[1])); l += [{"id": "x" + v, "combo": {"code": k, "mods": 6912}, "action": {"kind": "feature", "value": v}} for k, v in ((41, "shot.full"), (40, "launcher"))]; json.dump(l, open(sys.argv[1], "w"))
P
defaults write $D shots.enabled -bool true; defaults write $D textGrab.key -bool true; defaults write $D music.realSound -bool true; defaults write $D music.playerStyle particles; defaults write $D launcher.enabled -bool true; defaults write $D showRunning -bool true
sleep 1
case $REF in
  1b47cfb) source $Z/a-many.sh; source $Z/p-probe.sh;;
  3e2fe9f) source $Z/a-many.sh;;
  *) set -- full; source $Z/b-drag.sh; tally 40; source $Z/c-many.sh; set -- short; source $Z/a-many.sh;;
esac
section "end"; sudo pkill -f "log stream"; sleep 1; quit; crashes; head -20 "$OUT/perch-err.log"; wc -l "$OUT/replayd.log"
