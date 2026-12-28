# Temporary: shared by the parts of this zone.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT PWD0="$PWD" Z
osascript() { guard 15 /usr/bin/osascript "$@"; }  # never waits for a question of macOS
T0=$SECONDS; W="$HOME/zone"; T="$HOME/probe-tools"; mkdir -p "$W" "$T"; OSV=$(sw_vers -productVersion)
# Every verdict goes through here: a step that was not seen is VOID and never a pass.
TRIED=0; COUNTED=0; VOIDS=0
v() { TRIED=$((TRIED+1)); case "$1" in PASS) COUNTED=$((COUNTED+1)); pass "${*:2}" ;; FAIL) COUNTED=$((COUNTED+1)); fail "${*:2}" ;; *) VOIDS=$((VOIDS+1)); echo "VOID ${*:2}" ;; esac; }
# judge WHAT READY HAPPENED RIGHT WHY : READY, HAPPENED and RIGHT are 1 or 0
judge() { if [ "$2" != 1 ]; then v VOID "$1: not ready. $5"; elif [ "$3" != 1 ]; then v VOID "$1: the step itself did not take place. $5"; elif [ "$4" = 1 ]; then v PASS "$1. $5"; else v FAIL "$1. $5"; fi; }
is() { [ "$1" = "$2" ] && echo 1 || echo 0; }
some() { [ -n "$1" ] && echo 1 || echo 0; }
no() { [ "$1" = 1 ] && echo 0 || echo 1; }
both() { local x; for x in "$@"; do [ "$x" = 1 ] || { echo 0; return; }; done; echo 1; }
yes_() { "$@" >/dev/null 2>&1 && echo 1 || echo 0; }
low() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
has() { case "$(low "$1")" in *"$(low "$2")"*) echo 1 ;; *) echo 0 ;; esac; }
letters() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9'; }
within() { python3 -c "import sys; a,b,c=map(float,sys.argv[1:]); print(1 if b<=a<=c else 0)" "$@" 2>/dev/null || echo 0; }
calc() { python3 -c "print(round($1,2))" 2>/dev/null; }
now() { perl -MTime::HiRes -e 'printf "%.3f\n", Time::HiRes::time'; }
room() { [ $((SECONDS-T0+${1:-30})) -lt ${LIMIT:-1410} ] || { echo "NO TIME for ${2:-this}"; echo "${2:-this}" >> "$W/missed"; return 1; }; }
# upto SECONDS command... : waits until the command succeeds
upto() { local e=$(( SECONDS + $1 )); shift; while :; do "$@" >/dev/null 2>&1 && return 0; [ $SECONDS -lt $e ] || return 1; sleep 0.2; done; }
# part FILE SECONDS WHAT : one part by itself, with its own helpers. What it counted is added up here.
part() {
  room "$2" "the part “$3”" || return 0
  local t=$SECONDS a b c d; echo; echo "##### $3 ($(date +%T), second $((SECONDS-T0)) of $LIMIT)"; rm -f "$W/count"
  ( TRIED=0; COUNTED=0; VOIDS=0; FAILS=0; source "$Z/$1"; echo "$TRIED $COUNTED $VOIDS $FAILS" > "$W/count" )
  if [ -s "$W/count" ]; then read -r a b c d < "$W/count"; else a=0; b=0; c=0; d=0; fail "the part “$3” ended before its end"; fi
  TRIED=$((TRIED+a)); COUNTED=$((COUNTED+b)); VOIDS=$((VOIDS+c)); FAILS=$((FAILS+d)); N=$((N+30))
  asked "after $3"
  echo "##### $3: tried $a, counted $b, void $c, fails $d, $((SECONDS-t)) s"
}
front() { puppet front; }
# asked WHEN : whether macOS shows a question now, and its words
asked() { local n; n=$(puppet windows UserNotificationCenter 2>/dev/null | grep -c "#"); [ "$n" = 0 ] && return 0; echo "QUESTION of macOS ($1), $n on the screen: $(puppet ax com.apple.UserNotificationCenter 40 2>/dev/null | grep -oE '(value|desc|title)="[^"]*"' | tr '\n' ' ' | cut -c1-600)"; }
display_() { local i; for i in 1 2 3 4 5 6 7 8; do guard 12 /usr/sbin/screencapture -x /tmp/there.png 2>/dev/null; [ -s /tmp/there.png ] && return 0; caffeinate -u -t 2; puppet move $((500+i)) 500; sleep 4; done; return 1; }
# What is played: hear SECONDS gives the level of each half second, mid the middle one, late the loudest of the last three seconds, top the loudest
hear() { sound rms LoopIn "$1" | sed 's/.*: //'; }
mid() { python3 -c 'import sys; a=sorted(map(float,sys.argv[1:])); print(a[len(a)//2] if a else 0)' $1; }
late() { python3 -c 'import sys; a=[float(x) for x in sys.argv[1:]]; print(max(a[-6:]) if len(a)>=6 else 9)' $1; }
top() { python3 -c 'import sys; print(max([float(x) for x in sys.argv[1:]] or [0]))' $1; }
# mixer APP : the panel under the icon in the menu bar, on the mixer, until APP stands in it. MIXER: the mixer itself came up. closepanel : and away again
mixer() {
  local x i; MIXER=0; for i in 1 2; do
    x=$(baricon); [ -n "$x" ] && puppet click $x 12; sleep 1.2
    puppet clickon "Volume Mixer" --role AXButton >/dev/null 2>&1 && MIXER=1; sleep 0.9; puppet find "Volume of $1" --role AXSlider >/dev/null 2>&1 && return 0; puppet key esc; sleep 0.6
  done; return 1
}
closepanel() { puppet key esc; sleep 0.5; }
nt_closed() { ! puppet windows Perch | grep -q '"Perch Settings"'; }
closewin() { local i; for i in 1 2 3; do nt closeall >/dev/null 2>&1; sleep 0.5; nt_closed && return 0; done; }
# baricon : the middle of Perch's icon in the menu bar. On macOS 26 the icon is drawn by another program, so the item itself is asked first.
baricon() {
  local x all; all=$(puppet ax 2>/dev/null | grep "AXMenuBarItem" | grep -vE '\[-?[0-9]+,(-|[0-9]{3,})'); x=$(echo "$all" | grep 'desc="Perch"' | tail -1); [ -n "$x" ] || x=$(echo "$all" | tail -1)
  x=$(echo "$x" | sed -nE 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x.*/\1 \3/p' | awk '$1 > 400 {print int($1 + $2 / 2)}')
  [ -n "$x" ] || x=$(puppet windows Perch | grep 'layer 25' | head -1 | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \3/' | awk '{print int($1 + $2 / 2)}'); echo "$x"
}
away() { puppet move 330 760; sleep 0.8; }
# doc TEXT : a new document of TextEdit in front, the cursor at its end. docs : its text
DOCN=0
doc() { DOCN=$((DOCN+1)); local f="$W/page-$$-$RANDOM-$DOCN.txt" i; printf '%s' "${1:-}" > "$f"; for i in 1 2 3; do open -a TextEdit "$f"; sleep 1.2; [ "$(front)" = TextEdit ] && break; done; puppet key cmd+down; sleep 0.2; [ "$(front)" = TextEdit ]; }
docs() { eye doc; }
lopen() { eye shown || { puppet key alt+space; sleep 0.5; }; eye shown; }
lclose() { local i; for i in 1 2 3; do eye shown || return 0; puppet key alt+space; sleep 0.35; done; }
# q TEXT [wait] : a fresh launcher with this text. rows : what it shows, the chosen row with a star
q() { lclose; lopen || { echo "  the launcher does not open"; return 1; }; puppet type "$1"; sleep "${2:-0.6}"; }
rows() { eye rows "${1:-8}"; }
# go TEXT [wait] : a command of the launcher by its name, and only when it is the chosen row
go() { local r; q "$1" || return 1; r=$(rows 3); case "$r" in *"* $1"*) ;; *) echo "  the first row is not “$1”:"; echo "$r"; lclose; return 1 ;; esac; puppet key return; sleep "${2:-0.9}"; }
# the tools of the zone, all at once; afterwards which of them are there
build() {
  { python3 "$Z/take.py" src; cat "$Z/mic.swift"; } > "$W/mic.swift"
  ( swiftc -swift-version 5 "$W/mic.swift" -o bin/mic 2>&1 | grep -A6 error: | head -40 ) & ( clang -w -dynamiclib "$Z/gap.c" -framework ApplicationServices -lobjc -o bin/gap.dylib 2>&1 | grep -A4 error: | head -20 ) &
  local t; for t in sound eye hand nt; do ( swiftc -swift-version 5 "$Z/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -30 ) & done
  ( swiftc -O "$Z/probe.swift" -o "$T/probe" 2>&1 | grep -A6 error: | head -20 ) & wait
}
# a Mac that lets the script be heard, and hears what is played
loopback() {
  ( cd "$RUNNER_TEMP" && git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
  if [ -d "$RUNNER_TEMP/bh/BlackHole.driver" ]; then sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; fi
}
