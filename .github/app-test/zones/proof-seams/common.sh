# Temporary: what all parts use. Everything this zone needs lies in its own folder.
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8 OUT PYTHONDONTWRITEBYTECODE=1
osascript() { guard 15 /usr/bin/osascript "$@"; }  # never waits for a question of macOS
W="$HOME/zone"; mkdir -p "$W"; OSV=$(sw_vers -productVersion); SYS="/Library/Application Support/com.apple.TCC/TCC.db"
source $Z/judge.sh
APPS="$HOME/apps"; mkdir -p "$APPS"
now() { perl -MTime::HiRes -e 'printf "%.3f\n", Time::HiRes::time'; }
calc() { python3 -c "print(round($1,2))" 2>/dev/null; }
upto() { local e=$(( SECONDS + $1 )); shift; while :; do "$@" >/dev/null 2>&1 && return 0; [ $SECONDS -lt $e ] || return 1; sleep 0.2; done; }
# mk NAME : a small app of that name
mk() { local a="$APPS/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/wins "$a/Contents/MacOS/$1"
cat > "$a/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>$1</string><key>CFBundleIdentifier</key><string>test.$1</string><key>CFBundleExecutable</key><string>$1</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
codesign -s - --force "$a" 2>/dev/null; }
wopen() { local n="$1"; shift; [ -d "$APPS/$n.app" ] || mk "$n"; open -n -a "$APPS/$n.app" --args --log "$OUT/$n-keys.log" "$@"; sleep 1.2; }
wquit() { local n; for n in "$@"; do pkill -x "$n"; done; sleep 0.4; }
runs() { pgrep -x "$1" >/dev/null; }
fr() { hand frame "$1" "$2"; }
title() { case $1 in WinA) echo "Alpha one";; WinB) echo Beta;; WinM) echo Big;; WinL) echo Late;; WinQ) echo Quits;; esac; }
HOME1="303 207 701 503"; HOME2="200 150 1200 760"; MINW=1100x700; AREA=""
w() { fr "$1" "$(title "$1")"; }
want() { python3 - "$1" "$2" "${3:-0}" <<'P'
import sys,math
a=sys.argv[1];x,y,w,h=map(float,sys.argv[2].split());g=float(sys.argv[3])
U=dict(maximize=(0,0,1,1),left=(0,0,.5,1),right=(.5,0,1,1))
u=U[a];r=lambda v:math.floor(v+.5)
x0=r(x+u[0]*w);x1=r(x+u[2]*w);y0=r(y+u[1]*h);y1=r(y+u[3]*h)
print(x0,y0,x1-x0,y1-y0)
P
}
# window actions on ⌃⌥⇧⌘ and a key, through Settings' own file
ACT=(maximize left right stashLeft stashRight undo restore)
KEY=(0 5 6 31 32 37 38)
tilekeys() { mkdir -p "$SUP"; python3 - "$SUP/shortcuts.json" "${ACT[*]}" "${KEY[*]}" <<'P'
import sys, json
m = 256 + 512 + 2048 + 4096
json.dump([{"id": "t" + a, "combo": {"code": int(k), "mods": m}, "action": {"kind": "feature", "value": "tile." + a}} for a, k in zip(sys.argv[2].split(), sys.argv[3].split())], open(sys.argv[1], "w"))
P
defaults write $D shortcuts.enabled -bool true; }
code() { local i; for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = "$1" ] && echo "${KEY[$i]}"; done; }
do_() { hand hot "$(code "$1")"; sleep "${2:-0.9}"; }
settingsopen() { puppet windows Perch | grep -q '"Perch Settings"'; }
shut() { local i; for i in 1 2 3; do settingsopen || return 0; open -a /Applications/Perch.app; sleep 0.5; puppet key cmd+w; sleep 0.5; done; }
# pane_ NAME : Perch's Settings on that pane
pane_() { local i; open -a /Applications/Perch.app; for i in 1 2 3 4 5 6 7 8; do sleep 0.6; puppet axpress "$1" --exact --role AXButton >/dev/null 2>&1 && break; done; sleep 0.9; }
front() { puppet front; }
alpha() { runs WinA && [ "$(w WinA)" != none ] || { wquit WinA; wopen WinA "Alpha one:300,200,700,500"; }; }
beta() { runs WinB || wopen WinB "Beta:900,420,640,420"; }
begin() { hand set "$1" "$(title "$1")" $2 >/dev/null; hand raise "$1" "$(title "$1")" >/dev/null; sleep 0.2; F0=$(w "$1"); }
placed() { python3 $Z/tile.py fit "$2" "$AREA" "${3:-0}" "$(w "$1")" "${4:-120x80}"; }
moved() { python3 -c "a,b=[list(map(float,s.split())) for s in ('$1','$2')]; print(a,b); raise SystemExit(0 if abs(a[0]-b[0])+abs(a[1]-b[1])>60 else 1)"; }
between() { echo "$1, wanted $2 to $3"; [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
strip() { between "$(eye strip WinA "Alpha one")" 4 40; }
least() { python3 -c "import sys; a,b=sys.argv[1:]; print(a,'at most',b); raise SystemExit(0 if float(a)<=float(b) else 1)" "$1" "$2" 2>&1; }
area() { local i; for i in 1 2 3 4 5; do hand raise WinA "Alpha one" >/dev/null; do_ maximize; AREA=$(w WinA); python3 -c "
a=[float(v) for v in '$AREA'.split()]; s=[float(v) for v in '$(eye areas | head -1)'.split()]; raise SystemExit(0 if abs(a[0]-s[0])<2 and abs(a[1]-s[1])<2 and abs(a[2]-s[2])<2 and a[3]>s[3]*0.75 else 1)" && { echo "area $AREA, macOS says $(eye areas | head -1)"; return 0; }; sleep 1; done; fail "no area to measure with: $AREA"; AREA=""; }
rest() { puppet move 700 640; sleep 0.2; }
# part FILE SECONDS WHAT : one part. What the time does not allow is named at the end
part() { local t=$SECONDS; if [ $((SECONDS-T0+$2)) -ge $LIMIT ]; then echo "NO TIME for: $3"; LEFT="$LEFT$3; "; return; fi; echo; echo "##### $3 ($(date +%T), second $((SECONDS-T0)))"; source $Z/$1; echo "##### $3: $((SECONDS-t)) s"; }

# --- the microphone, and what the bubble of the dictation and the box of Swoop say
EV="$OUT/events.txt"; LV="$OUT/live.txt"; TW="$OUT/taps.txt"
micon() { awk -v t="$1" '$1+0>=t+0 && $2=="microphone" && $3=="on" {print $1; exit}' "$LV"; }
micoff() { [ -n "$1" ] && awk -v t="$1" '$1+0>=t+0 && $2=="microphone" && $3=="off" {print $1; exit}' "$LV"; }
live() { grep " microphone " "$LV" | tail -1 | cut -d' ' -f3; }
bubble() { grep " pill " "$EV" | tail -1 | cut -d' ' -f3-; }
said() { awk -v t="$1" '$1+0>=t+0' "$EV" | grep -E " (pill|box) " | cut -d' ' -f2- | tr '\n' ';' | cut -c1-260; }
quiet() { local i; for i in $(seq 1 "${1:-60}"); do [ "$(bubble)" = none ] && [ "$(live)" = off ] && { sleep 0.2; return 0; }; sleep 0.1; done; return 1; }
# calm : ends whatever still listens, so that the next try starts clean
calm() { quiet 8 && return 0; echo "    still on: microphone $(live), $(bubble). Ended with Esc"; puppet key esc; sleep 0.7; quiet 60 || { quit || force; sleep 1; start; shut; }; hand raise WinA "Alpha one" >/dev/null; }
texts() { mic doc "test.$1" | tr '[:upper:]' '[:lower:]'; }
asks() { awk -v t="$1" '$1+0>=t+0' "$EV" | grep -cE " box .*(needs a key|Writing|hear)"; }
WORDS="elephant piano garden coffee mountain bicycle camera umbrella jacket guitar rocket candle sugar island parrot hammer"; SAY="$WORDS"
next() { WORD=${SAY%% *}; SAY="${SAY#* } $WORD"; }
loopback() {
  ( cd "$RUNNER_TEMP" && guard 90 git clone -q --depth 1 https://github.com/ExistentialAudio/BlackHole.git && cd BlackHole && guard 200 xcodebuild -quiet -project BlackHole.xcodeproj -configuration Release -target BlackHole CONFIGURATION_BUILD_DIR="$RUNNER_TEMP/bh" PRODUCT_BUNDLE_IDENTIFIER=test.loop CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= GCC_PREPROCESSOR_DEFINITIONS='$GCC_PREPROCESSOR_DEFINITIONS kNumber_Of_Channels=2 kPlugIn_BundleID=\"test.loop\" kDriver_Name=\"Loop\" kHas_Driver_Name_Format=false kDevice_Name=\"LoopOut\" kDevice2_Name=\"LoopIn\" kDevice_HasInput=false kDevice2_HasOutput=false kDevice2_IsHidden=false' 2>&1 | grep -E "error|BUILD" | head -20 )
  if [ -d "$RUNNER_TEMP/bh/BlackHole.driver" ]; then sudo cp -R "$RUNNER_TEMP/bh/BlackHole.driver" "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo chown -R root:wheel "/Library/Audio/Plug-Ins/HAL/Loop.driver"; sudo killall coreaudiod; sleep 5; fi
}
build() {
  { python3 "$Z/take.py" src; cat "$Z/mic.swift"; } > "$W/mic.swift"; cp $Z/sound.swift $Z/hand.swift $Z/eye.swift $Z/wins.swift $Z/flip.swift $Z/seam.swift "$W/"
  local t; for t in mic sound hand eye wins flip seam; do ( swiftc -swift-version 5 "$W/$t.swift" -o "bin/$t" 2>&1 | grep -A6 error: | head -30 ) & done; wait
}

# --- Perch's switch in System Settings
DB() { sudo sqlite3 "$SYS" "SELECT auth_value FROM access WHERE client='$1' AND service='kTCCServiceAccessibility';" | tr -d '\n '; }
row_() { sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceAccessibility','$1',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1; }
closeset() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; }
paneset() { closeset; sleep 1; open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"; sleep 6; }
# press_ NAME WORD : presses the switch of that app. AT: when
press_() { local p; p=$(WHO=$1 flip press); AT=$(echo "$p" | sed -nE 's/^pressed ([0-9.]+) .*/\1/p'); [ -n "$AT" ] || AT=$(now); echo "    $1 switched $2: $p"; }
stored() { local i; for i in $(seq 1 24); do [ "$(DB "$1")" = "$2" ] && return 0; sleep 0.25; done; echo "stored $(DB "$1")"; return 1; }
# On this test Mac nobody can type a password, so its switch is set up to answer without one.
open_switch() { local R r
  for r in com.apple.tcc.util.admin system.preferences system.preferences.security; do sudo security authorizationdb write $r allow >/dev/null 2>&1; done
  paneset; echo "switches: Perch $(flip value), WinB $(WHO=WinB flip value), stored $(DB $D) and $(DB test.WinB)"; press_ WinB "first"; sleep 2
  R=$(log show --last 14s --info --debug --style compact --predicate 'process == "authd" OR subsystem == "com.apple.Authorization"' 2>/dev/null | grep -oE "(system|com\.apple)\.[A-Za-z0-9._-]+" | grep -vE "Authorization$|SecurityAgent|systempreferences$|authd|xpc" | sort -u | head -12); echo "rights: $(echo $R)"
  for r in $R; do security authorizationdb read "$r" >/dev/null 2>&1 && sudo security authorizationdb write "$r" allow >/dev/null 2>&1; done
  puppet key esc; sleep 1; paneset; echo "switches: Perch $(flip value), WinB $(WHO=WinB flip value), stored $(DB $D) and $(DB test.WinB)"; }
hits() { seam taps | tr ' ' '\n' | grep ':' | grep -vc '(off)'; }
# settled : System Settings out of the way, WinA in front and WinB behind it
settled() { closeset; sleep 1.2; runs WinA || alpha; runs WinB || beta; hand raise WinB "$(title WinB)" >/dev/null; sleep 0.5; hand raise WinA "$(title WinA)" >/dev/null; sleep 0.5; }
back_() { local i; for i in $(seq 1 60); do [ "$(hits)" = "$1" ] && { echo "after $(calc "$(now)-$AT") s"; return 0; }; sleep 0.3; done; echo "$(hits) of $1"; return 1; }
