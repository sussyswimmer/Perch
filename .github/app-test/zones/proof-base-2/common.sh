Z=${Z:-.github/app-test/zones/proof-base}; export OUT
swiftc -O $Z/hand.swift -o bin/hand 2>&1 | grep -A4 error:; swiftc -O $Z/wins.swift -o bin/wins 2>&1 | grep -A4 error:
APPS="$HOME/apps"; mkdir -p "$APPS"
mk() { local a="$APPS/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/wins "$a/Contents/MacOS/$1"
cat > "$a/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>$1</string><key>CFBundleIdentifier</key><string>test.$1</string><key>CFBundleExecutable</key><string>$1</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
P
codesign -s - --force "$a" 2>/dev/null; }
# wopen NAME args... : opens a test app, log at $OUT/NAME-keys.log
wopen() { local n="$1"; shift; [ -d "$APPS/$n.app" ] || mk "$n"; open -n -a "$APPS/$n.app" --args --log "$OUT/$n-keys.log" "$@"; sleep 1.2; }
wquit() { local n; for n in "$@"; do pkill -x "$n"; done; sleep 0.5; }
fr() { hand frame "$1" "$2"; }
# at NAME wanted got : compares two frames "x y w h"
same() { if [ "$2" = "$3" ]; then pass "$1: $3"; else fail "$1: wanted [$2] got [$3]"; fi; }
# wantf ACTION "x y w h of the area" [gap] : the frame an action should give, edges shared by neighbours
wantf() { python3 - "$1" "$2" "${3:-0}" <<'P'
import sys,math
a=sys.argv[1];x,y,w,h=map(float,sys.argv[2].split());g=float(sys.argv[3]);t=1/3
U=dict(maximize=(0,0,1,1),almostMaximize=(.05,.05,.95,.95),left=(0,0,.5,1),right=(.5,0,1,1),top=(0,0,1,.5),bottom=(0,.5,1,1),topLeft=(0,0,.5,.5),topRight=(.5,0,1,.5),bottomLeft=(0,.5,.5,1),bottomRight=(.5,.5,1,1),
firstThird=(0,0,t,1),centerThird=(t,0,2*t,1),lastThird=(2*t,0,1,1),firstTwoThirds=(0,0,2*t,1),lastTwoThirds=(t,0,1,1),topThird=(0,0,1,t),middleThird=(0,t,1,2*t),bottomThird=(0,2*t,1,1),topTwoThirds=(0,0,1,2*t),bottomTwoThirds=(0,t,1,1))
u=U[a];r=lambda v:math.floor(v+.5);x+=g;y+=g;w-=2*g;h-=2*g
x0=r(x+u[0]*w+(g/2 if u[0]>0 else 0));x1=r(x+u[2]*w-(g/2 if u[2]<1 else 0));y0=r(y+u[1]*h+(g/2 if u[1]>0 else 0));y1=r(y+u[3]*h-(g/2 if u[3]<1 else 0))
print(x0,y0,x1-x0,y1-y0)
P
}
# the 32 window actions on ⌃⌥⇧⌘ and a key, through Settings' own file
ACT=(maximize almostMaximize fullScreen center left right top bottom topLeft topRight bottomLeft bottomRight firstThird centerThird lastThird firstTwoThirds lastTwoThirds topThird middleThird bottomThird topTwoThirds bottomTwoThirds larger smaller nextDisplay previousDisplay stashLeft stashRight minimize hide undo restore)
KEY=(0 1 2 3 4 5 6 7 8 9 11 12 14 15 16 17 18 19 20 21 22 23 25 26 28 29 31 32 34 35 37 38)
tilekeys() { mkdir -p "$SUP"; python3 - "$SUP/shortcuts.json" "${ACT[*]}" "${KEY[*]}" <<'P'
import sys,json
json.dump([{"id":"t"+a,"combo":{"code":int(k),"mods":256+512+2048+4096},"action":{"kind":"feature","value":"tile."+a}} for a,k in zip(sys.argv[2].split(),sys.argv[3].split())],open(sys.argv[1],"w"))
P
defaults write $D shortcuts.enabled -bool true; }
do_() { local i; for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = "$1" ] && hand hot "${KEY[$i]}"; done; sleep "${2:-0.85}"; }
typed() { : > "$OUT/typed.tmp"; hand type a b c; sleep 0.3; tail -3 "$OUT/$1-keys.log"; }
feel() { hand arrive key 15; hand arrive move 15; hand arrive click 0 >/dev/null; hand state; }
SYS="/Library/Application Support/com.apple.TCC/TCC.db"
giveback() { sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceAccessibility','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; }
watching() { local i; for i in $(seq 1 "$1"); do echo "  $(date +%T) $(hand arrive key 8) | $(hand arrive move 8) | Perch taps $(hand taps Perch | grep -c ' on ')"; done; }
words() { local a b; a=$(grep -c KEY "$OUT/$1-keys.log"); hand type a b c d e f; sleep 0.6; b=$(grep -c KEY "$OUT/$1-keys.log"); [ $((b-a)) = 6 ] && pass "6 keys arrive ($2)" || fail "$((b-a)) of 6 keys arrive ($2)"; }
clicks() { local a b; a=$(grep -c DOWN "$OUT/$1-keys.log"); puppet click 420 420; puppet click 440 440; sleep 0.4; b=$(grep -c DOWN "$OUT/$1-keys.log"); [ $((b-a)) = 2 ] && pass "2 clicks arrive ($2)" || fail "$((b-a)) of 2 clicks arrive ($2)"; }

# --- of this zone
W0="303 207 701 503"; T=WinA; W="Alpha one"
back() { hand set WinA "Alpha one" $W0 >/dev/null; hand raise WinA "Alpha one"; sleep 0.1; }
lay_() { hand input "com.apple.keylayout.$1"; sleep 0.4; }
keysin() { grep -c " KEY " "$OUT/$1-keys.log"; }
newkeys() { grep " KEY " "$OUT/$1-keys.log" | tail -n "+$(($2+1))" | cut -d' ' -f2-4 | tr '\n' ' '; }   # NAME COUNT : what came after the first COUNT
running() { pgrep -x "$1" >/dev/null; }
# ⌘W only when Perch is in front: after a start without a window it would close the test app's own
closewin() { hand front | grep -q "^Perch|" && puppet key cmd+w; sleep 0.4; }
theresA() { running WinA && hand list | grep -q 'WinA "Alpha one"' || { echo "WinA is opened again"; pkill -x WinA; wopen WinA "Alpha one:300,200,700,500"; back; }; }
