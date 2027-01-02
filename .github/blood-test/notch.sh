# Temporary: read by app.sh. The notch: it opens under the pointer, shows its tabs, and lets go again; the
# players, the clipboard, and the door for assistants.
section "the notch"
stop || true; rm -f "$L"; puppet move 400 500
mkdir -p "$HOME/probe"; echo "under the notch" > "$HOME/probe/under.txt"; open -a TextEdit "$HOME/probe/under.txt"; sleep 2
defaults write $D clips.enabled -bool true; start "runs with the notch"; puppet windows Perch; shot notch-closed
rest "the closed notch at rest" 4
# The panel of the notch lies over the top of the screen, 366 points deep and mostly unseen.
open -a Finder; sleep 1; echo "in front: $(puppet front)"; box=$(puppet windows TextEdit | grep 'layer 0 ' | head -1 | sed 's/.*\[\([0-9]*\),\([0-9]*\) .*/\1 \2/'); echo "TextEdit at $box"
read -r bx by <<<"$box"; puppet click $((bx + 60)) $((by + 90)); sleep 1
[ "$(puppet front)" = TextEdit ] && pass "a click below the closed notch goes to the window under it" || fail "a click below the closed notch goes to the window under it: $(puppet front) is in front"
echo "copied for the check" | pbcopy; sleep 2
puppet move 960 300; puppet move 960 5; sleep 1.5; shot notch-open; puppet windows Perch; tree 140
seen Widgets --exact && pass "the notch opens under the pointer" || fail "the notch opens under the pointer"
# The lines behind the empty panel, where they run level at its right: five of one pixel, whose light the shader
# of the film gives as 174 together. Made for a sharper screen and then made smaller they had 104 to 118.
screencapture -x -R 1290,84,40,54 out/notch-lines.png; light=$(python3 .github/blood-test/pixels.py glow out/notch-lines.png)
[ "${light:-0}" -ge 150 ] && [ "$light" -le 200 ] && pass "the lines of the empty panel have their light ($light)" || fail "the lines of the empty panel have their light: ${light:-none}, not about 174"
# The middle of the thing with that name at the top of the screen: an app in the bar may have the same name.
top() { puppet find "$1" --exact 2>/dev/null | sed -nE 's/.*\[(-?[0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/p' | awk '$2 < 60 { print int($1 + $3 / 2), int($2 + $4 / 2); exit }'; }
# tab NAME WHAT X: a click on the tab shows what it holds. X is where it lies, for a tab without a name.
tab() {
  local p x y; p=$(top "$1"); [ -n "$p" ] && pass "the tab $1 has a name" || { fail "the tab $1 has a name"; p="$3 30"; }
  read -r x y <<<"$p"; puppet click "$x" "$y"; sleep 1.2; shot "notch-$1"
  seen "$2" && pass "the tab $1 opens" || { fail "the tab $1 opens: no $2"; tree 90; }
}
tab Now "Camera" 686; tab Calendar Today 723; tab Shelf Archive 760; tab Clipboard Recent 797
seen "copied for the check" && pass "what was copied is in the clipboard tab" || fail "what was copied is in the clipboard tab"
tab Timer Start 834
rest "the open notch at rest" 12
puppet move 400 600; sleep 2; shot notch-left; seen Widgets --exact && fail "the notch closes when the pointer leaves" || pass "the notch closes when the pointer leaves"
check "still runs after the notch" pgrep -x Perch

section "the door for assistants"
{ echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"check","version":"1"}}}'
  echo '{"jsonrpc":"2.0","method":"notifications/initialized"}'; echo '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'; sleep 8; } | perl -e 'alarm 20; exec @ARGV' "$APP/Contents/MacOS/Perch" --mcp > out/mcp.txt 2> out/mcp-err.txt &
talk=$!; sleep 5; door=$(pgrep -nx Perch); ps -o pid,etime,time,command -p "$door"
[ -s out/mcp.txt ] || { sample "$door" 1 -file out/mcp-sample.txt >/dev/null 2>&1; sed -n '/Call graph/,/Total number/p' out/mcp-sample.txt | head -60; }
wait $talk; echo "ended with $?"; cut -c1-300 out/mcp.txt
grep -q '"serverInfo"' out/mcp.txt && grep -q '"tools"' out/mcp.txt && pass "--mcp answers a greeting and lists its tools" || { fail "--mcp answers a greeting and lists its tools"; head -5 out/mcp-err.txt; }
[ "$(pgrep -x Perch | wc -l | tr -d ' ')" = 1 ] && pass "--mcp ends with its input" || fail "--mcp ends with its input: $(pgrep -x Perch | tr '\n' ' ')"

section "the players"
for one in player.float player clips.grab; do
  stop || fail "quits before $one"; start "runs with $one" --run $one; sleep 1; shot "${one/./-}"; puppet windows Perch
  case $one in
    player.float) listed '"Player" layer 3 ' && pass "the floating player opens" || fail "the floating player opens";;
    player) listed '"Perch" layer 26 ' && pass "the large player opens" || fail "the large player opens";;
  esac; puppet key esc; sleep 1
done
shot after-escape; check "still runs after the players" pgrep -x Perch
stop || fail "quits at the end"
defaults delete $D clips.enabled
