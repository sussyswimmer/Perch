# Temporary: read by more.sh. Window control (the ring on the right Option key, edges, stashing) and the door of
# Swoop. Nobody gives this Mac a key for a model, so Swoop is asked and has to say that it needs one.
# frame: the front window of TextEdit as left, top, width, height
frame() { box "$(front_of TextEdit)"; }
# now TEST: TEST is an expression of x y w h of that window and W H of the screen. True when it holds at this moment
now() {
  python3 - "$1" $WH $(frame) <<'P' 2>/dev/null
import sys
W, H, x, y, w, h = map(int, sys.argv[2:8]); near = lambda a, b, by=14: abs(a - b) <= by
sys.exit(0 if eval(sys.argv[1]) else 1)
P
}
# is NAME TEST: asks for four seconds
is() { local i; for i in $(seq 1 14); do now "$2" && { pass "$1"; return 0; }; sleep 0.3; done; fail "$1: window at $(frame), screen $WH"; return 1; }
# step BEFORE NAME TEST ACTION...: does ACTION and asks like is. BEFORE is what has to be true of the window first, "" for
# anything but TEST itself. Without that the step shows nothing, and then it fails and says so.
step() {
  local before="${1:-not ($3)}" name="$2" test="$3" was; shift 3; was=$(frame)
  if now "$before"; then "$@"; is "$name" "$test"; else "$@"; fail "$name: shows nothing, as the window was at ${was:-no place} before it"; return 1; fi
}
ring() { puppet hold "$@"; sleep 1; }
# shows SIZE: whether Perch has a window of that size on the screen
shows() { case "$(puppet windows Perch)" in *" $1]"*) return 0;; esac; return 1; }
# text: what stands in the window of TextEdit
text() { AXAPP=com.apple.TextEdit puppet value ring --role AXTextArea 2>&1; }
# saved WORDS...: the settings of Perch with one of the words in their names, on one line
saved() { defaults read $D 2>/dev/null | grep -E "$(tr ' ' '|' <<<"$*")" | tr -d '\n' | tr -s ' ' | cut -c1-400; }
WH=$(python3 - "$(puppet screens | head -1)" <<'P'
import re, sys
m = re.search(r'\(([-\d.]+), ([-\d.]+), ([\d.]+), ([\d.]+)\)', sys.argv[1]); print(*(int(float(v)) for v in m.groups()[2:]) if m else (1920, 1080))
P
); echo "screen $WH"
# The ring, and the preview of where the window will go, which covers the whole screen
RING=260x260; PREVIEW=${WH/ /x}
# What Perch places ends above its dock. What macOS tiles goes down to the edge of the screen.
ABOVE="y + h < H - 40"; WHOLE="near(x, 0) and near(w, W) and $ABOVE"; LEFT="near(x, 0) and near(w, W / 2)"; RIGHT="near(x + w, W) and near(w, W / 2)"
# macOS tiles windows at the edges too, and Perch keeps out of it then. So that is off until it has its own turn.
EDGES="EnableTilingByEdgeDrag EnableTopTilingByEdgeDrag"
swiftc -O .github/blood-test/taps.swift -o bin/taps 2>&1 | grep -A4 error:; [ -x bin/taps ] || echo "the tool that lists event taps is not built"

section "window control"
pgrep -x Perch >/dev/null && { stop || true; }; rm -f "$L"; defaults write $D ring.enabled -bool true; defaults write $D launcher.enabled -bool true
# The program that tiles starts anew, so it surely knows its switches. macOS brings it back at once.
restart_tiling() { killall WindowManager 2>/dev/null || echo "WindowManager does not run"; sleep 2; }
for k in $EDGES; do defaults write com.apple.WindowManager $k -bool false; done; restart_tiling
allow_screen 1; shut TextEdit Preview Calculator; close_folders; page "$HOME/probe/ring.txt" "ring " 400 200 600 500; sleep 1; echo "window $(frame)"
start "runs with the ring"; open -a TextEdit; puppet move 700 450; rest "the ring waiting, at rest" 5
echo "in front: $(puppet front); settings: $(saved ring tiling)"
[ "$(count_windows)" -gt 0 ] && ! shows $RING && pass "the ring is out of sight until it is called" || fail "the ring is out of sight until it is called: $(count_windows) windows"
# The pointer rests in the middle of the ring, and the middle makes the window as large as the screen.
hold_still() {
  local t h up=no; taps "$(pid)" 5 > out/taps.txt & t=$!; sleep 0.3; puppet hold ropt -- 3.0 & h=$!; sleep 1.5; puppet windows Perch
  shows $RING && { up=yes; pass "holding the right Option key shows the ring"; } || fail "holding the right Option key shows the ring: $(puppet front) is in front"
  shows $PREVIEW && pass "and where the window will go" || fail "and where the window will go"
  shot ring; wait $h; sleep 1; [ $up = yes ] && ! shows $RING && pass "letting go takes the ring away" || fail "letting go takes the ring away: it was there: $up"
  wait $t; cat out/taps.txt; rm -f out/taps.txt
}
step "" "letting go in the middle: the whole screen above the dock" "$WHOLE" hold_still
step "" "ring and left arrow: left half" "$LEFT" ring ropt -- 0.7 left 0.3
# The same key goes round only while the ring stays. A new hold begins with the half again.
step "" "left twice in one hold: two thirds" "near(x, 0) and near(w, W * 2 / 3)" ring ropt -- 0.7 left left 0.3
step "" "left three times in one hold: a third" "near(x, 0) and near(w, W / 3)" ring ropt -- 0.7 left left left 0.3
step "" "left in a new hold: the half again" "$LEFT" ring ropt -- 0.7 left 0.3
step "" "ring and right arrow: right half" "$RIGHT" ring ropt -- 0.7 right 0.3
step "" "ring and Return: the whole screen" "$WHOLE" ring ropt -- 0.7 return 0.3
step "" "ring and Z: one step back" "$RIGHT" ring ropt -- 0.7 z 0.3
step "$RIGHT" "Escape leaves the window where it was" "$RIGHT" ring ropt -- 0.7 left 0.3 esc 0.3
point_left() { puppet move 700 450; puppet hold ropt -- 2.5 & local h=$!; sleep 1; puppet move 560 450; sleep 0.5; shot ring-left; wait $h; sleep 1; }
step "" "pointing left in the ring: left half" "$LEFT" point_left
[ "$(text)" = "ring " ] && pass "the keys of the ring stay out of the text" || fail "the keys of the ring stay out of the text: $(text)"
open -a TextEdit; sleep 1; puppet key cmd+down; puppet type "free"; sleep 1
[ "$(text)" = "ring free" ] && pass "letters are letters again after the ring" || fail "letters are letters again after the ring: $(text)"
largest() { ask "maximize"; puppet key return; }
step "" "the launcher moves the window that was in front" "$WHOLE" largest

section "a window dragged to the edge"
# to_edge PICTURE: drags the window by its title bar to the right edge and holds it there. The pointer makes sixty steps
# of 20 ms, but here each takes about three times as long. So nothing is said about when it arrives: Perch is watched
# from the first step to the release. SHOWN says whether it showed where the window will go, LOOKS how often it was
# looked for while the window lay at the edge, still held. The picture is of that moment.
to_edge() {
  local x y w h d f t came=never pane=never; SHOWN="not tried"; LOOKS=0; read -r x y w h <<<"$(frame)"; [ -n "${h:-}" ] || { echo "no window to drag"; return 1; }
  puppet drag $((x + w / 2)) $((y + 12)) $((${WH% *} - 1)) 500 1.2 6 & d=$!; SHOWN=no; t=$SECONDS
  while kill -0 $d 2>/dev/null && [ $((SECONDS - t)) -lt 40 ]; do
    # First where the window is and then whether the pane shows, and a look counts only when the button was down after it.
    f=$(frame); f=${f%% *}
    if shows $PREVIEW; then [ $SHOWN = yes ] || { SHOWN=yes; pane="$((SECONDS - t)) s"; puppet windows Perch | grep "$PREVIEW\]"; shot "$1"; }; fi
    if [ "${f:-0}" -gt $((${WH% *} - 1 - w / 2 - 15)) ] && kill -0 $d 2>/dev/null; then
      [ $LOOKS -gt 0 ] || came="$((SECONDS - t)) s"; LOOKS=$((LOOKS + 1)); [ $LOOKS = 4 ] && [ $SHOWN = no ] && shot "$1"
    fi; sleep 0.1
  done
  wait $d; echo "the window came to the edge after: $came; the pane after: $pane; $LOOKS looks at the edge"; sleep 1
}
edges() { local k; for k in $EDGES; do echo "$k=$(defaults read com.apple.WindowManager $k 2>/dev/null || echo unset)"; done | tr '\n' ' '; }
place TextEdit 400 200 600 500; sleep 1; echo "macOS: $(edges)"
step "" "a window dropped at the right edge takes the right half above the dock" "$RIGHT and $ABOVE" to_edge snap
SNAPS=$SHOWN; [ "$SHOWN" = yes ] && pass "at the edge Perch shows where the window will go" || fail "at the edge Perch shows where the window will go: $SHOWN, after $LOOKS looks"
[ "$SNAPS" = yes ] && ! shows $PREVIEW && pass "and no more once it is there" || fail "and no more once it is there: it was there: $SNAPS"
# Perch looks at the switches of macOS every four seconds. Nobody has touched them then, and that is on.
for k in $EDGES; do defaults delete com.apple.WindowManager $k; done; restart_tiling; sleep 6
place TextEdit 400 200 600 500; sleep 1; to_edge snap-mac; echo "macOS: $(edges), and the window is at $(frame)"
[ "$SNAPS" = yes ] && [ "$SHOWN" = no ] && [ $LOOKS -ge 3 ] && ! now "near(x, 400) and near(y, 200)" && pass "where macOS tiles at the edges Perch keeps out of it" || fail "where macOS tiles at the edges Perch keeps out of it: Perch showed where it goes: $SHOWN, after $LOOKS looks, and before, when macOS did not tile: $SNAPS"

section "a window stashed at the edge"
# A strip of 18 points stays. Out, the window stands at the edge it waits at, as large as it was.
STRIP="near(x + w, 18) and near(w, 600, 30)"; BESIDE="near(x, 0) and near(w, 600, 30)"
stash_now() { echo "in front: $(puppet front); kept on disk: $(saved ring.stashed)"; }
quits() { local what="with a stashed window"; now "$STRIP" || what="with no window stashed"; stop && pass "quits $what" || fail "quits $what"; }
place TextEdit 400 200 600 500; open -a TextEdit; sleep 1; puppet move 900 500
step "" "ring, Shift and left: only a strip is left" "$STRIP" ring ropt+shift -- 0.7 left 0.3; shot stashed; stash_now
step "$STRIP" "touching the strip brings the window out" "$BESIDE" puppet move 0 450; sleep 1
step "$BESIDE" "leaving it sends the window back" "$STRIP" puppet move 1500 500; sleep 1
step "$STRIP" "quitting brings the window back" "$BESIDE" quits
start "runs again"; open -a TextEdit; sleep 1; RSTRIP="near(x, W - 18) and near(w, 600, 30)"
step "" "ring, Shift and right: a strip at the right" "$RSTRIP" ring ropt+shift -- 0.7 right 0.3
killed() { stash_now; kill -9 "$(pid)"; sleep 1; echo "killed, and the window is at $(frame)"; start "runs after being killed"; stash_now; }
step "$RSTRIP" "after being killed Perch brings the window back" "near(x + w, W) and near(w, 600, 30)" killed

section "Swoop"
# swoop on|off SECONDS: waits until its window is on the screen, or gone
swoop() {
  local i state; for i in $(seq 1 $(($2 * 4))); do
    case "$(puppet windows Perch)" in *'"Swoop" layer'*) state=on;; *) state=off;; esac
    [ $state = "$1" ] && return 0; sleep 0.25
  done; return 1
}
# asks_swoop: opens the line, asks something and waits for the note. SENT is when
asks_swoop() {
  local i; puppet key ctrl+opt+s; swoop on 3; sleep 0.7; puppet type "write hello"; sleep 0.7; puppet key return; SENT=$SECONDS
  for i in $(seq 1 12); do seen "needs a key" && return 0; sleep 0.25; done; return 1
}
open -a TextEdit; sleep 1; stop || true; defaults write $D swoop.enabled -bool true; start "runs with Swoop"; rest "Swoop waiting, at rest" 5
allow_screen 1; open -a TextEdit; sleep 1; BEFORE_SWOOP=$(text)
[ "$(count_windows)" -gt 0 ] && swoop off 1 && pass "Swoop is out of sight until it is called" || fail "Swoop is out of sight until it is called: $(count_windows) windows"
OPEN=no; puppet key ctrl+opt+s; swoop on 3 && { OPEN=yes; pass "its key opens the line"; } || fail "its key opens the line"; sleep 0.7; puppet windows Perch; shot swoop-line
puppet key esc
if [ $OPEN = no ]; then fail "Escape closes the line: it was not open"; elif swoop off 3; then pass "Escape closes the line"
else fail "Escape closes the line: $(puppet front) is in front"; puppet windows Perch; shot swoop-esc; tree 40; puppet key ctrl+opt+s; fi
NOTE=no; asks_swoop && { NOTE=yes; pass "without a key it says so"; } || { fail "without a key it says so"; tree 40; }; shot swoop-key
case "$BEFORE_SWOOP" in ring*) [ "$(text)" = "$BEFORE_SWOOP" ] && pass "what was typed stayed in Swoop" || fail "what was typed stayed in Swoop: $(text)";; *) fail "what was typed stayed in Swoop: the text behind cannot be read: $BEFORE_SWOOP";; esac
# The line is closed by now, and what it says is a note: Escape is not for it. It goes by itself after eight seconds, or with a click.
swoop off 14 && WENT=yes || WENT=no; T=$((SECONDS - SENT)); echo "$T seconds after the question"
[ $NOTE = yes ] && [ $WENT = yes ] && [ $T -ge 6 ] && [ $T -le 13 ] && pass "the note goes by itself" || fail "the note goes by itself: it was there: $NOTE, it went: $WENT"
if asks_swoop && puppet clickon "needs a key" --role AXButton && swoop off 3 && [ $((SECONDS - SENT)) -lt 7 ]; then pass "a click takes the note away"
else fail "a click takes the note away: $((SECONDS - SENT)) seconds after the question"; puppet windows Perch; fi
stop && pass "quits with Swoop on" || fail "quits with Swoop on"; for k in swoop.enabled ring.enabled launcher.enabled; do defaults delete $D $k; done; shut TextEdit; rm -f "$HOME/probe/ring.txt"
