# Temporary: read by app.sh. Window control (the ring on the right Option key, edges, stashing) and the door of
# Swoop. Nobody gives this Mac a key for a model, so Swoop is asked once and has to say that it needs one.
# frame: the front window of TextEdit as left, top, width, height
frame() { puppet windows TextEdit | grep ' layer 0 ' | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'; }
# is NAME TEST: TEST is an expression of x y w h of that window and W H of the screen, tried for four seconds
is() {
  local i; for i in $(seq 1 14); do python3 - "$2" $WH $(frame) <<'P' 2>/dev/null && { pass "$1"; return 0; }
import sys
W, H, x, y, w, h = map(int, sys.argv[2:8]); near = lambda a, b, by=14: abs(a - b) <= by
sys.exit(0 if eval(sys.argv[1]) else 1)
P
  sleep 0.3; done; fail "$1: window at $(frame), screen $WH"; return 1
}
ring() { puppet hold "$@"; sleep 1; }
WH=$(python3 - "$(puppet screens | head -1)" <<'P'
import re, sys
m = re.search(r'\(([-\d.]+), ([-\d.]+), ([\d.]+), ([\d.]+)\)', sys.argv[1]); print(*(int(float(v)) for v in m.groups()[2:]) if m else (1920, 1080))
P
); echo "screen $WH"

section "window control"
pgrep -x Perch >/dev/null && { stop || true; }; rm -f "$L"; defaults write $D ring.enabled -bool true
for a in Preview Calculator Finder; do osascript -e "tell application \"$a\" to close windows" >/dev/null 2>&1; done
printf 'ring ' > "$HOME/probe/ring.txt"; open -a TextEdit "$HOME/probe/ring.txt"; sleep 2
osascript -e 'tell application "TextEdit" to set bounds of front window to {400, 200, 1000, 700}'; sleep 1; FIRST=$(frame); echo "window $FIRST"
start "runs with the ring"; puppet move 700 450; rest "the ring waiting, at rest" 5
A=$(count_windows); puppet hold ropt -- 2.5 & H=$!; sleep 1.5; puppet windows Perch; shot ring
puppet windows Perch | grep -q '260x260' && pass "holding the right Option key shows the ring" || fail "holding the right Option key shows the ring: $A windows, then $(count_windows)"
wait $H; sleep 1; [ "$(frame)" = "$FIRST" ] && pass "letting go in the middle of nothing moves nothing" || echo "the middle of the ring: $FIRST, then $(frame)"
ring ropt -- 0.5 left 0.3; is "ring and left arrow: left half" "near(x, 0) and near(w, W / 2)"
ring ropt -- 0.5 left 0.3; is "the same again: a third" "near(x, 0) and near(w, W / 3)"
ring ropt -- 0.5 right 0.3; is "ring and right arrow: right half" "near(x + w, W) and near(w, W / 2)"
ring ropt -- 0.5 return 0.3; is "ring and Return: the whole screen" "near(x, 0) and near(w, W)"
ring ropt -- 0.5 z 0.3; is "ring and Z: one step back" "near(w, W / 2)"
ring ropt -- 0.5 left 0.3 esc 0.3; is "Escape leaves the window where it was" "near(w, W / 2)"
puppet hold ropt -- 2.0 & H=$!; sleep 0.9; puppet move 560 450; sleep 0.6; shot ring-left; wait $H; is "pointing left in the ring: left half" "near(x, 0) and near(w, W / 2)"
open -a TextEdit; sleep 1; puppet key cmd+down; puppet type "free"; sleep 1; in_text free && pass "letters are letters again after the ring" || fail "letters are letters again after the ring"
ask "maximize"; puppet key return; is "the launcher moves the window that was in front" "near(x, 0) and near(w, W)"

section "a window dragged to the edge"
osascript -e 'tell application "TextEdit" to set bounds of front window to {400, 200, 1000, 700}'; sleep 1
defaults read com.apple.WindowManager EnableTilingByEdgeDrag 2>/dev/null || echo "the edge tiling of macOS: not set"
set -- $(frame); puppet drag $(($1 + $3 / 2)) $(($2 + 12)) $((${WH% *} - 1)) 500 1.2 0.8 & H=$!; sleep 2.1; shot snap; wait $H; sleep 1
is "a window dropped at the right edge takes the right half" "near(x + w, W) and near(w, W / 2)"; defaults read $D 2>/dev/null | grep -i 'tiling\|snap' || true

section "a window stashed at the edge"
osascript -e 'tell application "TextEdit" to set bounds of front window to {400, 200, 1000, 700}'; sleep 1; puppet move 900 500
ring ropt+shift -- 0.5 left 0.3; is "ring, Shift and left: only a strip is left" "x + w < 60"; shot stashed
puppet move 4 450; is "touching the strip brings the window out" "x >= -2"; puppet move 1500 500; is "leaving it sends the window back" "x + w < 60"
stop && pass "quits with a stashed window" || fail "quits with a stashed window"; is "quitting brings the window back" "x >= 0 and near(w, 600, 30)"
start "runs again"; open -a TextEdit; sleep 1; ring ropt+shift -- 0.5 right 0.3; is "stashed on the right" "x > W - 60"
kill -9 "$(pid)"; sleep 1; start "runs after being killed with a stashed window"; is "the window of before is back" "x >= 0 and x + w <= W + 2"
defaults read $D ring.stashed 2>/dev/null | head -3

section "Swoop"
open -a TextEdit; sleep 1; stop || true; defaults write $D swoop.enabled -bool true; start "runs with Swoop"; rest "Swoop waiting, at rest" 5
open -a TextEdit; sleep 1; A=$(count_windows); puppet key ctrl+opt+s; sleep 1.5; puppet windows Perch; shot swoop-line
[ "$(count_windows)" -gt "$A" ] && pass "its key opens the line" || fail "its key opens the line: $A windows before"
puppet type "write hello"; sleep 1; puppet key return; sleep 3; shot swoop-key; tree 40
says "needs a key" && pass "without a key it says so" || fail "without a key it says so"
in_text hello && fail "what was typed went into the app behind" || pass "what was typed stayed in Swoop"
puppet key esc; sleep 1; puppet key esc; sleep 1; [ "$(count_windows)" -le "$A" ] && pass "Escape closes it" || { fail "Escape closes it"; puppet windows Perch; }
stop && pass "quits with Swoop on" || fail "quits with Swoop on"; defaults delete $D swoop.enabled; defaults delete $D ring.enabled
