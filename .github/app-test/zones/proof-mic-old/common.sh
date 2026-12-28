# Temporary: shared by the parts of this zone.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT PWD0="$PWD"
osascript() { guard 15 /usr/bin/osascript "$@"; }  # never waits for a question of macOS
T0=$SECONDS; W="$HOME/zone"; mkdir -p "$W"; OSV=$(sw_vers -productVersion)
python3 "$Z/take.py" src > "$W/mic.swift" && cat "$Z/mic.swift" >> "$W/mic.swift"
( swiftc -swift-version 5 "$W/mic.swift" -o bin/mic 2>&1 | grep -A6 error: | head -60 ) & ( swiftc -swift-version 5 "$Z/sound.swift" -o bin/sound 2>&1 | grep -A6 error: | head -20 ) & ( clang -w -dynamiclib "$Z/gap.c" -framework ApplicationServices -lobjc -o bin/gap.dylib 2>&1 | grep -A4 error: | head -30 ) & wait
for t in mic sound gap.dylib; do [ -x "bin/$t" ] || fail "$t was not built"; done
# Every verdict goes through here: a step that was not seen is VOID and never a pass.
TRIED=0; COUNTED=0; VOIDS=0
v() { TRIED=$((TRIED+1)); case "$1" in PASS) COUNTED=$((COUNTED+1)); pass "${*:2}" ;; FAIL) COUNTED=$((COUNTED+1)); fail "${*:2}" ;; *) VOIDS=$((VOIDS+1)); echo "VOID ${*:2}" ;; esac; }
# judge WHAT READY HAPPENED RIGHT WHY : READY, HAPPENED and RIGHT are 1 or 0
judge() { if [ "$2" != 1 ]; then v VOID "$1: not ready. $5"; elif [ "$3" != 1 ]; then v VOID "$1: the step itself did not take place. $5"; elif [ "$4" = 1 ]; then v PASS "$1. $5"; else v FAIL "$1. $5"; fi; }
tally() { echo "tried $TRIED, counted $COUNTED, void $VOIDS"; [ "$COUNTED" -ge "$1" ] || fail "too few tests counted: $COUNTED of at least $1"; }
is() { [ "$1" = "$2" ] && echo 1 || echo 0; }
some() { [ -n "$1" ] && echo 1 || echo 0; }
no() { [ "$1" = 1 ] && echo 0 || echo 1; }
both() { local x; for x in "$@"; do [ "$x" = 1 ] || { echo 0; return; }; done; echo 1; }
within() { python3 -c "import sys; a,b,c=map(float,sys.argv[1:]); print(1 if b<=a<=c else 0)" "$@" 2>/dev/null || echo 0; }
calc() { python3 -c "print(round($1,2))" 2>/dev/null; }
now() { perl -MTime::HiRes -e 'printf "%.3f\n", Time::HiRes::time'; }
room() { [ $((SECONDS-T0+${1:-30})) -lt ${LIMIT:-1410} ] || { echo "NO TIME for ${2:-this}"; return 1; }; }
EV="$OUT/events.txt"; LV="$OUT/live.txt"
since() { awk -v t="$1" '$1+0>=t+0' "$EV"; }
# waitev T SECONDS WORDS : until the watcher writes a line with these words
waitev() { local n=$(( ${2%.*} * 9 )); while :; do since "$1" | grep -qE "$3" && return 0; n=$((n-1)); [ $n -gt 0 ] || return 1; sleep 0.08; done; }
# onat T : when the microphone went on, at T or later. offat T : when it went off after that. live : what it is now
KIND=microphone
onat() { awk -v t="$1" -v k="$KIND" '$1+0>=t+0 && $2==k && $3=="on" {print $1; exit}' "$LV"; }
offat() { [ -n "$1" ] && awk -v t="$1" -v k="$KIND" '$1+0>=t+0 && $2==k && $3=="off" {print $1; exit}' "$LV"; }
live() { grep " $KIND " "$LV" | tail -1 | cut -d' ' -f3; }
bubble() { grep " $FACE " "$EV" | tail -1 | cut -d' ' -f3-; }
unseen() { grep -c "let go unseen" "$OUT/perch-err.log" 2>/dev/null; true; }
part() { grep "^$1" "$W/held.txt" | head -1 | awk '{print $2}'; }
last() { grep "^$1" "$W/held.txt" | tail -1 | awk '{print $2}'; }
sentences() { mic doc | tr '[:upper:]' '[:lower:]' | grep -o "bring the" | wc -l | tr -d ' '; }
next() { WORD=${SAY%% *}; SAY="${SAY#* } $WORD"; }
# begin : Perch with the test's part in it. It comes back once Perch answers, so what follows is the first the new Perch is asked
begin() {
  local i t; defaults write $D didFirstRun -bool true; t=$(now)
  open --env "DYLD_INSERT_LIBRARIES=$PWD0/bin/gap.dylib" -a /Applications/Perch.app --stdout "$OUT/perch-out.log" --stderr "$W/err.log"; for i in $(seq 1 40); do alive && break; sleep 0.25; done
  alive || { fail "Perch did not start"; return 1; }; waitev "$t" 20 " notch ."; sleep "${1:-3}"
  echo "Perch runs, pid $(pid), answers after $(calc "$(since "$t" | grep ' notch .' | head -1 | cut -d' ' -f1)-$t") s, the test's part is in it: $([ -f "/tmp/gap-$(pid)" ] && echo yes || echo NO)"
}
keep() { cat "$W/err.log" >> "$OUT/perch-err.log" 2>/dev/null; : > "$W/err.log"; }
unseen() { grep -c "let go unseen" "$W/err.log" 2>/dev/null; true; }
front() { puppet front; }
# text : TextEdit is in front and its text has the keyboard
text() { local i; for i in 1 2 3 4; do [ "$(front)" = TextEdit ] && return 0; [ "$(front)" = Perch ] && closewin; open -a TextEdit "$W/page.txt"; sleep 0.7; puppet click 300 400; sleep 0.4; done; [ "$(front)" = TextEdit ]; }
# until the bubble (or the box) is gone and the microphone is off
quiet() { local i; for i in $(seq 1 120); do [ "$(bubble)" = none ] && [ "$(live)" = off ] && { sleep 0.3; return 0; }; sleep 0.1; done; return 1; }
# take KEY SECONDS HOW WORD : holds the key that long; the sentence ends just before the let-go. WORD - means nothing is said.
# DOWN, UP (the moments), END (when it says that it listens no more), LATE (END after UP), MIC (when the microphone was on: from DOWN, until UP), NEW (let-gos that Perch noticed by itself), SAID (sentences that were written)
FACE=pill; DURING=:
take() {
  local key="$1" secs="$2" how="${3:--}" word="${4:--}" k u0 s0 lead
  u0=$(unseen); s0=$(sentences); BEFORE="$(bubble)/$(live)"; T=$(now); touch "$W/held"; ( $DURING ) > /dev/null 2>&1 &
  mic hold "$key" "$W/held" "$how" "$(pid)" > "$W/held.txt" & k=$!
  if [ "$word" != - ]; then lead=$(calc "max($secs-2.3,0.6)"); sleep "$lead"; afplay "$W/$word.aiff"; sleep 0.25; else sleep "$secs"; fi
  [ -n "${SHOT:-}" ] && shot "$SHOT"; rm -f "$W/held"; wait $k
  DOWN=$(part down); UP=$(last up); OFF=$(last off)
  waitev "${UP:-$T}" "${WAIT:-22}" " $FACE .*$([ $FACE = box ] && echo '(needs a key|heard)' || echo '(Done|Copied|none)')"; sleep 0.7
  LISTENED=$(awk -v t="${DOWN:-0}" -v u="${UP:-0}" -v f="$FACE" '$1>=t && $1<=u && $2==f && /Listening/ {n=1} END {print n+0}' "$EV")
  END=$(awk -v t="${DOWN:-0}" -v f="$FACE" '$1>=t && $2==f { if (/Listening/) on=1; else if (on) { print $1; exit } }' "$EV"); LATE=""; [ -n "$END" ] && LATE=$(calc "$END-$UP")
  ON=$(onat "${DOWN:-0}")
  if [ -z "$ON" ] && [ "$LISTENED" = 1 ] && [ $KIND = microphone ] && KIND=device && [ -n "$(onat "${DOWN:-0}")" ]; then ON=$(onat "${DOWN:-0}"); echo "  macOS does not say it of Perch alone, the device itself is asked"; else KIND=${KIND0:-microphone}; fi; KIND0=$KIND
  GOES=$(offat "$ON"); MICON=""; [ -n "$ON" ] && MICON=$(calc "$ON-$DOWN"); MICOFF=""; [ -n "$GOES" ] && MICOFF=$(calc "$GOES-$UP")
  # So short a hold that the words of the bubble may not be read in time: the microphone itself tells.
  if [ "$secs" = 0.5 ] && [ "$LISTENED" = 0 ] && [ -n "$ON" ]; then LISTENED=1; END=$GOES; LATE=$MICOFF; fi
  NEW=$(( $(unseen) - u0 )); SAID=$(( $(sentences) - s0 )); quiet
  WHY="$(calc "$UP-$DOWN") s down; microphone on ${MICON:-NEVER} s after the press, off ${MICOFF:-NEVER} s after the let-go; stopped listening ${LATE:-NEVER} s after it, noticed by itself $NEW, sentences $SAID$([ "$word" != - ] && echo ", $word"), before $BEFORE, $(since "$T" | grep " $FACE " | cut -d' ' -f3- | tr '\n' ';' | cut -c1-200)"
}
over() { [ -n "$END" ] && [ "$(live)" = off ] && return 0; shot still-open; puppet key esc; sleep 0.6; echo "  still open, now ended with Esc: microphone $(live)"; }
# did HOW : 1 when what was to happen in the hold did happen
did() {
  local h; for h in ${1//+/ }; do case "$h" in
    gone) grep -qE '^gap closed [1-9][0-9]* kept 0 told, silent' "$W/held.txt" ;; again) grep -q '^again [0-9]' "$W/held.txt" ;; doze) grep -qE '^gap closed 0 kept [1-9][0-9]* told, told' "$W/held.txt" ;; away) grep -q '^away .* away$' "$W/held.txt" ;; *) true ;;
  esac || { echo 0; return; }; done; echo 1
}
tell() { grep -E '^(gap|away)' "$W/held.txt" | tr '\n' ' '; }
idle() { is "$BEFORE" none/off; }
# held NAME KEY SECONDS HOW : a hold as always. It lasts until the let-go, Perch is shown the let-go itself, the words are there once and the microphone is off
held() {
  local ready want=1 w=-; [ "$3" = 0.5 ] && want=0 || { next; w=$WORD; }
  text && ready=1 || ready=0; take "$2" "$3" "${4:--}" "$w"
  judge "$1, held $3 s" "$(both "$ready" "$(idle)")" "$(both "$LISTENED" "$(some "$OFF")" "$(some "$ON")" "$(did "${4:--}")")" "$(both "$(within "${LATE:-99}" -0.03 "${MOST:-0.7}")" "$(within "${MICOFF:-99}" -0.03 "${MOST:-0.7}")" "$(is $NEW 0)" "$(is "$SAID" $want)" "$(is "$(live)" off)")" "$(tell)$WHY"; over
}
# lost NAME KEY SECONDS HOW : the tap is not shown the let-go. It ends within about a second all the same, and the words are there once
lost() {
  local ready least=0 news; next; text && ready=1 || ready=0; WAIT=${WAIT:-16} take "$2" "$3" "$4" "$WORD"; news=$(is $NEW 1); case "$4" in *again*) least=-1.5; news=$(within $NEW 0 1) ;; esac
  judge "$1, let-go $4" "$(both "$ready" "$(idle)")" "$(both "$LISTENED" "$(some "$OFF")" "$(some "$ON")" "$(did "$4")")" "$(both "$(within "${LATE:-99}" $least 1.2)" "$(within "${MICOFF:-99}" $least 1.2)" "$news" "$(is "$SAID" 1)" "$(is "$(live)" off)")" "$(tell)$WHY"; over
}
# a Mac that lets the script be heard
loopback() {
  ( cd "$RUNNER_TEMP" && git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
  if [ -d "$RUNNER_TEMP/bh/BlackHole.driver" ]; then sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; fi
  sound list; sound default LoopOut; sound default LoopIn input
}
