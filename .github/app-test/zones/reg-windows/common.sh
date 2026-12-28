# Temporary: what all parts use. Everything this zone needs lies in its own folder.
Z=.github/app-test/zones/reg-windows; export OUT PYTHONDONTWRITEBYTECODE=1
for t in hand eye wins flip feye asker goes; do swiftc -O $Z/$t.swift -o bin/$t > "$HOME/build-$t.txt" 2>&1 & done; clang -O1 $Z/still.c -o bin/still > "$HOME/build-still.txt" 2>&1 & wait
for t in hand eye wins flip feye asker goes still; do [ -x bin/$t ] || { fail "the tool $t did not compile"; grep -A4 error: "$HOME/build-$t.txt" | head -12; }; done
source $Z/judge.sh
APPS="$HOME/apps"; mkdir -p "$APPS"
# mk NAME [PROGRAM] [MORE KEYS] : a small app of that name
mk() { local a="$APPS/$1.app"; mkdir -p "$a/Contents/MacOS"; cp bin/${2:-wins} "$a/Contents/MacOS/$1"
cat > "$a/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict><key>CFBundleName</key><string>$1</string><key>CFBundleIdentifier</key><string>test.$1</string><key>CFBundleExecutable</key><string>$1</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>NSHighResolutionCapable</key><true/><key>NSPrincipalClass</key><string>NSApplication</string>$3</dict></plist>
P
codesign -s - --force "$a" 2>/dev/null; }
# wopen NAME args... : opens a test app, log at $OUT/NAME-keys.log
wopen() { local n="$1"; shift; [ -d "$APPS/$n.app" ] || mk "$n"; open -n -a "$APPS/$n.app" --args --log "$OUT/$n-keys.log" "$@"; sleep 1.2; }
wquit() { local n; for n in "$@"; do pkill -x "$n"; done; sleep 0.5; }
runs() { pgrep -x "$1" >/dev/null; }
fr() { hand frame "$1" "$2"; }
# want ACTION "x y w h of the area" [gap] : the frame an action should give, edges shared by neighbours
want() { python3 - "$1" "$2" "${3:-0}" <<'P'
import sys,math
a=sys.argv[1];x,y,w,h=map(float,sys.argv[2].split());g=float(sys.argv[3])
U=dict(maximize=(0,0,1,1),left=(0,0,.5,1),right=(.5,0,1,1),top=(0,0,1,.5),bottom=(0,.5,1,1),topLeft=(0,0,.5,.5),topRight=(.5,0,1,.5),bottomLeft=(0,.5,.5,1),bottomRight=(.5,.5,1,1))
u=U[a];r=lambda v:math.floor(v+.5);x+=g;y+=g;w-=2*g;h-=2*g
x0=r(x+u[0]*w+(g/2 if u[0]>0 else 0));x1=r(x+u[2]*w-(g/2 if u[2]<1 else 0));y0=r(y+u[1]*h+(g/2 if u[1]>0 else 0));y1=r(y+u[3]*h-(g/2 if u[3]<1 else 0))
print(x0,y0,x1-x0,y1-y0)
P
}
# the window actions on ⌃⌥⇧⌘ and a key, through Settings' own file. 40 Minimize All, 45 Unminimize All, 46 a script that writes down when it ran
ACT=(maximize almostMaximize fullScreen center left right top bottom topLeft topRight bottomLeft bottomRight firstThird centerThird lastThird larger smaller stashLeft stashRight minimize hide undo restore)
KEY=(0 1 2 3 4 5 6 7 8 9 11 39 14 15 16 25 26 31 32 34 35 37 38)
tilekeys() { mkdir -p "$SUP"; python3 - "$SUP/shortcuts.json" "${ACT[*]}" "${KEY[*]}" "$OUT/fired.txt" <<'P'
import sys, json
m = 256 + 512 + 2048 + 4096
l = [{"id": "t" + a, "combo": {"code": int(k), "mods": m}, "action": {"kind": "feature", "value": "tile." + a}} for a, k in zip(sys.argv[2].split(), sys.argv[3].split())]
l += [{"id": "c" + v, "combo": {"code": k, "mods": m}, "action": {"kind": "command", "value": v}} for v, k in dict(minimizeall=40, unminimizeall=45).items()]
l += [{"id": "mark", "combo": {"code": 46, "mods": m}, "action": {"kind": "script", "value": "perl -MTime::HiRes=time -e 'printf qq(%.3f\\n), time' >> '" + sys.argv[4] + "'"}}]
json.dump(l, open(sys.argv[1], "w"))
P
defaults write $D shortcuts.enabled -bool true; }
code() { local i; for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = "$1" ] && echo "${KEY[$i]}"; done; }
do_() { hand hot "$(code "$1")"; sleep "${2:-0.85}"; }
marks() { if [ -f "$OUT/fired.txt" ]; then wc -l < "$OUT/fired.txt" | tr -d ' '; else echo 0; fi; }
# heard: a key still reaches Perch now
heard() { local b i; b=$(marks); hand hot 46; for i in 1 2 3 4 5 6 7 8; do [ "$(marks)" -gt "$b" ] && return 0; sleep 0.25; done; echo "$b marks, still $(marks)"; return 1; }
AREA=""; MINW=1100x700; HOME1="303 207 701 503"; HOME2="200 150 1200 760"
shut() { local i; for i in 1 2 3; do [ "$(puppet front)" = Perch ] && { puppet key cmd+w; sleep 0.4; }; sleep 0.2; done; }
until_() { local i w="$1"; shift; for i in $(seq 1 16); do [ "$("$@")" = "$w" ] && return 0; sleep 0.3; done; echo "[$("$@")] and [$w]"; return 1; }
infront() { until_ "$1" puppet front; }
title() { case $1 in WinA) echo "Alpha one";; WinM) echo Big;; WinS) echo Slow;; WinL) echo Late;; esac; }
home() { [ "$1" = WinA ] && echo "$HOME1" || echo "$HOME2"; }
size() { home "$1" | cut -d' ' -f3-; }
least() { [ "$1" = WinA ] && echo 120x80 || echo $MINW; }
w() { fr "$1" "$(title "$1")"; }
alpha() { runs WinA && [ "$(w WinA)" != none ] || { wquit WinA; wopen WinA "Alpha one:300,200,700,500"; }; }
big() { runs WinM || wopen WinM "Big:200,150,1200,760;min=$MINW"; }
begin() { [ -n "$AREA" ] || void "the free room of the screen is not known"; hand set "$1" "$(title "$1")" $(home "$1") >/dev/null; hand raise "$1" "$(title "$1")" >/dev/null; sleep 0.15; [ "$1" = WinS ] && sleep 0.6; F0=$(w "$1"); }
# placed APP ACTION GAP : is it where that action puts it, its smallest size counted
placed() { python3 $Z/tile.py fit "$2" "$AREA" "$3" "$(w "$1")" "$(least "$1")"; }
moved() { python3 -c "a,b=[list(map(float,s.split())) for s in ('$1','$2')]; print(a,b); raise SystemExit(0 if abs(a[0]-b[0])+abs(a[1]-b[1])>60 else 1)"; }
near() { python3 -c "a,b=[list(map(float,s.split())) for s in ('$1','$2')]; print(a,b); raise SystemExit(0 if all(abs(p-q)<=${3:-2} for p,q in zip(a,b)) else 1)"; }
between() { echo "$1, wanted $2 to $3"; [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
# grab APP DX X Y [SECONDS HOLD] : by its title bar, that far from its left side
grab() { local f; f=($(w "$1")); puppet drag $((${f[0]%.*}+$2)) $((${f[1]%.*}+14)) "$3" "$4" "${5:-0.6}" "${6:-0.4}"; sleep 1.2; }
green() { puppet click $(hand button "$1" "$(title "$1")" AXFullScreenButton 2>/dev/null || hand button "$1" "$(title "$1")" AXZoomButton); sleep 1.6; }
# area: what Maximize gives, measured, and checked against what macOS says is free
area() { local i; for i in 1 2 3 4 5; do hand raise WinA "Alpha one" >/dev/null; do_ maximize; AREA=$(w WinA); python3 -c "
a=[float(v) for v in '$AREA'.split()]; s=[float(v) for v in '$(eye areas | head -1)'.split()]; raise SystemExit(0 if abs(a[0]-s[0])<2 and abs(a[1]-s[1])<2 and abs(a[2]-s[2])<2 and a[3]>s[3]*0.75 else 1)" && { echo "area $AREA, macOS says $(eye areas | head -1)"; return 0; }; sleep 1; done; fail "no area to measure with: $AREA"; AREA=""; }
rest() { puppet move 700 640; sleep 0.2; } # the pointer away from every edge, so that it brings no stashed window out
st() { hand mins "$1" | grep -oE '=[01]' | tr -d '=\n'; } # 1 for each window in the Dock, by title
where() { echo "$(hand spaces | tail -1), $(hand front)"; }
# at APP TITLE : that window is in front, has the keys and is on top
at() { local f a t i j r; f=$(hand front); echo "$(where)"; IFS='|' read -r a t i j r <<< "$f"; [ "$a" = "$1" ] && [ "$t" = "$2" ] && [ "$i" = "$j" ]; }
soonat() { local i; for i in 1 2 3 4 5 6 7 8; do at "$1" "$2" >/dev/null && return 0; sleep 0.4; done; at "$1" "$2"; }
typed() { local n b g; n=$(grep -c KEY "$OUT/$1-keys.log"); if [ -x bin/goes ]; then g=$(goes a b c); else hand type a b c; g="an app nobody saw"; fi; sleep 0.2; b=$(grep -c KEY "$OUT/$1-keys.log"); echo "$((b-n)) of 3, macOS gave them to $g, in front $(hand front)"; [ $((b-n)) = 3 ]; }
# hearing APP : does what is typed arrive in its window? When not, one click in its title bar, as a person would do, and again
HEARS=""
hearing() { local o f; HEARS=yes; o=$(typed "$1") && return 0; echo "    typed: $o"; f=($(w "$1")); puppet click $((${f[0]%.*}+350)) $((${f[1]%.*}+14)); sleep 0.4; o=$(typed "$1") || HEARS=""; echo "    typed after a click in its title bar: $o"; }
clearlog() { sudo pkill -f "log stream" 2>/dev/null; :; }
