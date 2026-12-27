# Temporary: what all parts use.
AREA=later; MINW=1100x700; HOME1="303 207 701 503"; HOME2="200 150 1200 760"
for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = bottomRight ] && KEY[$i]=39; done
shut() { local i; for i in 1 2 3; do [ "$(puppet front)" = Perch ] && { puppet key cmd+w; sleep 0.4; }; sleep 0.2; done; }
until_() { local i w="$1"; shift; for i in $(seq 1 16); do [ "$("$@")" = "$w" ] && return 0; sleep 0.3; done; echo "[$("$@")] and [$w]"; return 1; }
quitall() { local a; for a in "$@"; do guard 8 osascript -e "tell application \"$a\" to quit" >/dev/null 2>&1; done; sleep 0.8; }
# more keys, all with the four modifiers: 40 Minimize All, 45 Unminimize All, 46 a script that writes down when it ran
morekeys() { python3 - "$SUP/shortcuts.json" "$OUT/fired.txt" <<'P'
import sys, json
l = json.load(open(sys.argv[1])); m = 256 + 512 + 2048 + 4096
l += [{"id": "c" + v, "combo": {"code": k, "mods": m}, "action": {"kind": "command", "value": v}} for v, k in dict(minimizeall=40, unminimizeall=45).items()]
l += [{"id": "mark", "combo": {"code": 46, "mods": m}, "action": {"kind": "script", "value": "perl -MTime::HiRes=time -e 'printf qq(%.3f\\n), time' >> '" + sys.argv[2] + "'"}}]
json.dump(l, open(sys.argv[1], "w"))
P
}
marks() { if [ -f "$OUT/fired.txt" ]; then wc -l < "$OUT/fired.txt" | tr -d ' '; else echo 0; fi; }
# heard: a key still reaches Perch now
heard() { local b i; b=$(marks); hand hot 46; for i in 1 2 3 4 5 6 7 8; do [ "$(marks)" -gt "$b" ] && return 0; sleep 0.25; done; echo "$b marks, still $(marks)"; return 1; }
title() { case $1 in WinA) echo "Alpha one";; WinM) echo Big;; WinS) echo Slow;; WinL) echo Late;; esac; }
home() { [ "$1" = WinA ] && echo "$HOME1" || echo "$HOME2"; }
size() { home "$1" | cut -d' ' -f3-; }
least() { [ "$1" = WinA ] && echo 120x80 || echo $MINW; }
w() { fr "$1" "$(title "$1")"; }
begin() { [ -n "$AREA" ] || void "the free room of the screen is not known"; hand set "$1" "$(title "$1")" $(home "$1"); hand raise "$1" "$(title "$1")"; sleep 0.15; [ "$1" = WinS ] && sleep 0.6; F0=$(w "$1"); }
# placed APP ACTION GAP : is it where that action puts it, its smallest size counted
placed() { python3 $Z/tile.py fit "$2" "$AREA" "$3" "$(w "$1")" "$(least "$1")"; }
moved() { python3 -c "a,b=[list(map(float,s.split())) for s in ('$1','$2')]; print(a,b); raise SystemExit(0 if abs(a[0]-b[0])+abs(a[1]-b[1])>60 else 1)"; }
near() { python3 -c "a,b=[list(map(float,s.split())) for s in ('$1','$2')]; print(a,b); raise SystemExit(0 if all(abs(p-q)<=${3:-2} for p,q in zip(a,b)) else 1)"; }
between() { echo "$1, wanted $2 to $3"; [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
# grab APP DX X Y [SECONDS HOLD] : by its title bar, that far from its left side
grab() { local f; f=($(w "$1")); puppet drag $((${f[0]%.*}+$2)) $((${f[1]%.*}+14)) "$3" "$4" "${5:-0.6}" "${6:-0.4}"; sleep 1.2; }
green() { puppet click $(hand button "$1" "$(title "$1")" AXFullScreenButton 2>/dev/null || hand button "$1" "$(title "$1")" AXZoomButton); sleep 1.6; }
# area: what Maximize gives, measured, and checked against what macOS says is free
area() { local i; for i in 1 2 3 4 5; do hand raise WinA "Alpha one"; do_ maximize; AREA=$(w WinA); python3 -c "
a=[float(v) for v in '$AREA'.split()]; s=[float(v) for v in '$(eye areas | head -1)'.split()]; raise SystemExit(0 if abs(a[0]-s[0])<2 and abs(a[1]-s[1])<2 and abs(a[2]-s[2])<2 and a[3]>s[3]*0.75 else 1)" && { echo "area $AREA, macOS says $(eye areas | head -1)"; return 0; }; sleep 1; done; fail "no area to measure with: $AREA"; AREA=""; }
rest() { puppet move 700 640; sleep 0.2; } # the pointer away from every edge, so that it brings no stashed window out
