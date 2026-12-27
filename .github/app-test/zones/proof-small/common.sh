# Temporary: shared by the parts of this zone.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT
T0=$SECONDS; W="$HOME/zone"; mkdir -p "$W"
for t in $TOOLS; do ( swiftc -swift-version 5 "$Z/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -40 ) & done; wait
for t in $TOOLS; do [ -x "bin/$t" ] || fail "$t was not built"; done
osascript() { guard 15 /usr/bin/osascript "$@"; }  # never waits for a question of macOS
# Every verdict goes through here: a step that was not seen is VOID and never a pass.
TRIED=0; COUNTED=0; VOIDS=0
v() { TRIED=$((TRIED+1)); case "$1" in PASS) COUNTED=$((COUNTED+1)); pass "${*:2}" ;; FAIL) COUNTED=$((COUNTED+1)); fail "${*:2}" ;; *) VOIDS=$((VOIDS+1)); echo "VOID ${*:2}" ;; esac; }
# judge WHAT READY HAPPENED RIGHT WHY : READY, HAPPENED and RIGHT are 1 or 0
judge() { if [ "$2" != 1 ]; then v VOID "$1: not ready. $5"; elif [ "$3" != 1 ]; then v VOID "$1: the step itself did not take place. $5"; elif [ "$4" = 1 ]; then v PASS "$1. $5"; else v FAIL "$1. $5"; fi; }
tally() { echo "tried $TRIED, counted $COUNTED, void $VOIDS"; [ "$COUNTED" -ge "$1" ] || fail "too few tests counted: $COUNTED of at least $1"; }
is() { [ "$1" = "$2" ] && echo 1 || echo 0; }
low() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
has() { case "$(low "$1")" in *"$(low "$2")"*) echo 1 ;; *) echo 0 ;; esac; }
no() { [ "$1" = 1 ] && echo 0 || echo 1; }
both() { local x; for x in "$@"; do [ "$x" = 1 ] || { echo 0; return; }; done; echo 1; }
either() { local x; for x in "$@"; do [ "$x" = 1 ] && { echo 1; return; }; done; echo 0; }
within() { python3 -c "import sys; a,b,c=map(float,sys.argv[1:]); print(1 if b<=a<=c else 0)" "$@" 2>/dev/null || echo 0; }
calc() { python3 -c "print(round($1,2))"; }
now() { perl -MTime::HiRes -e 'printf "%.3f\n", Time::HiRes::time'; }
room() { [ $((SECONDS-T0+${1:-30})) -lt ${LIMIT:-1410} ] || { echo "NO TIME for ${2:-this}"; return 1; }; }
letters() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9'; }
data() { printf '%s' "$1" | xxd -p | tr -d '\n'; }
# the bubble and the notices, with the time of each change
EV="$OUT/events.txt"; see watch "$EV" & WATCH=$!
# since T : what the watcher wrote from then on
since() { awk -v t="$1" '$1+0>=t+0' "$EV"; }
# waitev T SECONDS WORDS : until the watcher writes a line with these words
waitev() { local n=$(( ${2%.*} * 9 )); while :; do since "$1" | grep -qE "$3" && return 0; n=$((n-1)); [ $n -gt 0 ] || return 1; sleep 0.08; done; }
# notice NAME T TITLE DETAIL [SECONDS] : waits for it, takes its picture, reads it with the eyes of macOS
notice() {
  local seen=0 f got up whole=0; waitev "$2" "${5:-6}" "notch .*$3" && seen=1; sleep 0.45; f="$OUT/notice-$1.png"; if [ -n "${GRAB:-}" ]; then guard 6 see grab "$f"; else guard 8 screencapture -x -R660,0,600,170 "$f"; fi
  up=$(since "$2" | grep " notch " | tail -1 | cut -c1-200); got=$(hand read "$f"); whole=$(both "$(has "$(letters "$got")" "$(letters "$3")")" "$(has "$(letters "$got")" "$(letters "$4")")" "$(no "$(has "$got" "…")")")
  NOTE_SEEN=$seen; judge "notice “$3 / $4” is whole on screen" 1 $seen "$whole" "macOS reads: $got"; [ $seen = 1 ] || echo "  the notch said: $up"
}
lopen() { eye shown || { puppet key alt+space; sleep 0.5; }; eye shown; }
lclose() { local i; for i in 1 2 3; do eye shown || return 0; puppet key alt+space; sleep 0.35; done; }
# go TEXT [wait] : a command of the launcher by its name, and only when it is the chosen row
go() { local r; lclose; lopen || { echo "  the launcher does not open"; return 1; }; puppet type "$1"; sleep 0.6; r=$(eye rows 3); case "$r" in *"* $1"*) ;; *) echo "  the first row is not “$1”:"; echo "$r"; lclose; return 1 ;; esac; puppet key return; sleep "${2:-0.9}"; }
# a Mac that lets the script hear what is played, and be heard
loopback() {
  ( cd "$RUNNER_TEMP" && git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
  if [ -d "$RUNNER_TEMP/bh/BlackHole.driver" ]; then sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; fi
  sound list; sound default LoopOut; sound default LoopIn input
}

# from the zone of the tiles
PZ="$Z"; W_=1920; H=1080; ICON=52
nosettings() { puppet windows Perch | grep -q '"Perch Settings"' || return 0; osascript -e 'tell application "System Events" to tell process "Perch" to click (first button of window "Perch Settings" whose subrole is "AXCloseButton")' >/dev/null 2>&1; sleep 0.6; }
# lay "kind:size:label,..." : Perch starts again with these tiles, Settings closed. The label of a tile has + for a comma.
lay() { quit || force; python3 "$Z/tiles.py" "$1" $W_ $H $ICON; sed -i '' -e 's/+/,/g' "$SUP/layout.json"; start; sleep 1.5; nosettings; }
away() { puppet move 960 500 4; sleep 0.6; }
dump() { puppet ax 2>/dev/null > /tmp/ax.txt; }
but() { dump; grep "AXButton desc=\"$1\"" /tmp/ax.txt | grep -oE 'value="[A-Za-z]*"' | head -1 | cut -d'"' -f2; }
R() { defaults export $D /tmp/d.plist; python3 -c "
import plistlib; v=plistlib.load(open('/tmp/d.plist','rb')).get('$1'); print(v.decode() if isinstance(v,bytes) else v)"; }
place() { R weather.place | python3 -c "
import json,sys
try: d=json.load(sys.stdin); print(d['name'] + ', ' + str(d.get('region')) + ', ' + str(d.get('country')))
except Exception: print('none')"; }
bring() { local i y; for i in $(seq 1 16); do y=$(puppet center "$1" --exact --role AXStaticText 2>/dev/null | cut -d' ' -f2); [ -n "$y" ] || { echo "no row $1"; return 1; }; if [ "$y" -gt 760 ]; then puppet scroll 1100 600 -160; elif [ "$y" -lt 330 ]; then puppet scroll 1100 600 90; else return 0; fi; sleep 0.4; done; return 1; }
# ask PATTERN SECONDS WORDS : tells Perch these words on its test line and waits for the answer. A is that answer.
M=/tmp/measure.txt; [ -f $M ] || : > $M
ask() { local n i; n=$(wc -l < $M); tell perch.measure "$3"; waitm $((n+1)) "$1" "$2"; }
waitm() { local i; A=""; for i in $(seq 1 $(($3*5))); do A=$(tail -n "+$1" $M | grep -E "$2" | tail -1 | cut -d' ' -f2-); [ -n "$A" ] && return 0; sleep 0.2; done; return 1; }
