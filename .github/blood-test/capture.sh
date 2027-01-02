# Temporary: read by app.sh. Pictures of the screen from the key to the file, marking one up, pinning one,
# and the Calculator: what is typed, what it answers, and that the last line outlives a quick end.
section "pictures of the screen"
T="$HOME/probe/taken"; rm -rf "$T"; mkdir -p "$T"; pgrep -x Perch >/dev/null && { stop || true; }; rm -f "$L"
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$T"; defaults write $D launcher.enabled -bool true
allow kTCCServiceScreenCapture
# macOS asks once a month whether an app may still see the screen. Here it was asked just now.
G="$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist"; mkdir -p "${G%/*}"
/usr/libexec/PlistBuddy -c "Add :$D dict" -c "Add :$D:kScreenCaptureApprovalLastAlerted date $(date -v+300d '+%a %b %d %T %Z %Y')" -c "Add :$D:kScreenCaptureApprovalLastUsed date $(date -v+300d '+%a %b %d %T %Z %Y')" -c "Add :$D:kScreenCapturePrivacyHintDate date $(date -v+300d '+%a %b %d %T %Z %Y')" "$G" 2>&1 | head -2
size() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel/ {printf "%s%s", s, $2; s="x"}'; }
newest() { ls -t "$T" | head -1; }
# framed SECONDS: waits for the card with the picture that was taken
framed() { local i; for i in $(seq 1 $(($1 * 4))); do [ -n "$(where Annotate --exact)" ] && return 0; sleep 0.25; done; return 1; }
no_card() { local i; for i in $(seq 1 "${1:-60}"); do [ -z "$(where Annotate --exact)" ] && return 0; sleep 0.25; done; return 1; }
# grab ROW: chooses a way to take a picture in the launcher
grab() { open -a TextEdit; sleep 1; ask "$1"; puppet key return; gone; sleep 1.2; }
printf 'a page to look at ' > "$HOME/probe/page.txt"; open -a TextEdit "$HOME/probe/page.txt"; sleep 2
WHOLE=$(screencapture -x out/whole.png; size out/whole.png); echo "the screen: $WHOLE"
start "takes the whole screen" --run shot.full; A=$(count_windows)
if framed 8; then
  pass "the card shows what was taken"; shot capture-card; puppet click $(where Save --exact); sleep 1.5; F=$(newest); echo "file: $F $(size "$T/$F")"
  [ "$(size "$T/$F")" = "$WHOLE" ] && pass "the file holds the whole screen" || fail "the file holds the whole screen: $(size "$T/$F"), not $WHOLE"
  no_card && pass "the card goes by itself" || fail "the card goes by itself"
else fail "the card shows what was taken"; shot capture-nothing; cat out/err.txt | tail -5; fi
B=$(count_windows); grab "screenshot area"; [ "$(count_windows)" -gt "$B" ] && pass "the screen stands still for an area" || fail "the screen stands still for an area"
puppet move 500 400; sleep 0.5; shot capture-area; puppet key esc; sleep 1; [ "$(count_windows)" -le "$B" ] && [ -z "$(where Annotate --exact)" ] && pass "Escape takes no picture" || fail "Escape takes no picture"
N=$(ls "$T" | wc -l); grab "screenshot area"; puppet drag 400 300 800 600 0.8; if framed 6; then
  puppet click $(where Save --exact); sleep 1.5; F=$(newest); S1=$(size "$T/$F"); K=$((${WHOLE%x*} / 1920)); [ "$K" -ge 1 ] || K=1; echo "area: $F $S1, $K pixels per point"
  python3 - "$S1" "$K" <<'P' && pass "an area is as large as it was drawn" || fail "an area is as large as it was drawn: $S1"
import sys
w, h = map(int, sys.argv[1].split("x")); k = int(sys.argv[2]); sys.exit(0 if abs(w - 400 * k) <= 2 * k and abs(h - 300 * k) <= 2 * k else 1)
P
  [ "$(ls "$T" | wc -l)" -eq $((N + 1)) ] && pass "no file writes over another" || fail "no file writes over another: $(ls "$T")"
else fail "an area gives a picture"; shot capture-area-nothing; puppet key esc; fi
no_card; W=$(AXAPP=com.apple.TextEdit puppet windows TextEdit | head -1); echo "$W"; grab "screenshot window"; shot capture-window
read -r WX WY WW WH <<<"$(echo "$W" | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"; puppet click $((WX + WW / 2)) $((WY + WH / 2))
if framed 6; then
  puppet click $(where Save --exact); sleep 1.5; F=$(newest); [ "$(size "$T/$F")" = "$((WW * ${K:-1}))x$((WH * ${K:-1}))" ] && pass "a window is taken without its shadow" || fail "a window is taken without its shadow: $(size "$T/$F") for ${WW}x${WH}"
  cp "$T/$F" out/window.png
else fail "a click takes the window"; puppet key esc; fi

section "marking a picture"
no_card; grab "screenshot area"; puppet drag 400 300 900 700 0.8
if framed 6; then
  B=$(count_windows); puppet click $(where Annotate --exact); sleep 2; shot capture-editor; E=$(where Arrow --exact)
  if [ -n "$E" ]; then
    pass "Annotate opens the picture"; puppet windows Perch; puppet click $E; sleep 0.5; puppet drag 860 480 1040 600 0.6; sleep 0.5
    puppet click $(where Text --exact); sleep 0.3; puppet click 900 440; sleep 0.5; puppet type "Marked"; sleep 1; shot capture-marked; rm -f "$T"/*; puppet key esc; sleep 0.3; puppet key cmd+s; sleep 2; F=$(newest); cp "$T/$F" out/marked.png 2>/dev/null
    [ -n "$F" ] && pass "Command-S saves the marked picture" || fail "Command-S saves the marked picture"
    python3 - out/marked.png <<'P' && pass "the arrow is in the file" || fail "the arrow is in the file"
import subprocess, struct, sys, zlib
# A flat copy without a library: the share of strongly red points.
subprocess.run(["sips", "-s", "format", "bmp", sys.argv[1], "--out", "out/marked.bmp"], capture_output=True)
b = open("out/marked.bmp", "rb").read(); at = struct.unpack_from("<I", b, 10)[0]; step = struct.unpack_from("<H", b, 28)[0] // 8
red = sum(1 for i in range(at, len(b) - step, step) if b[i + 2] > 200 and b[i + 1] < 110 and b[i] < 110); print("red points:", red); sys.exit(0 if red > 300 else 1)
P
    puppet click $(where Done --exact); sleep 1.5; [ -z "$(where Arrow --exact)" ] && pass "Done closes the editor" || fail "Done closes the editor"
  else fail "Annotate opens the picture"; tree 120; fi
else fail "a picture to mark"; puppet key esc; fi
no_card; B=$(count_windows); grab "pin last screenshot"; sleep 1; shot capture-pin; puppet windows Perch
[ "$(count_windows)" -gt "$B" ] && pass "the last picture is pinned" || fail "the last picture is pinned"
stop && pass "quits with a pin on the screen" || fail "quits with a pin on the screen"; puppet windows Perch | grep -q . && fail "nothing of it is left" || pass "nothing of it is left"
"$APP/Contents/MacOS/Perch" --freeze-check out > out/freeze.txt 2>&1; echo "code $?"; cut -c1-160 out/freeze.txt | head -12

section "the Calculator"
SHEETS="$HOME/Library/Application Support/Perch/tally/sheets.json"; rm -rf "${SHEETS%/*}"
start "opens the Calculator" --run tool.tally; sleep 1; shot calculator; puppet windows Perch
says "Calculator Scratchpad" && pass "the sheet has its name" || { fail "the sheet has its name"; tree 80; }
puppet type "price = 40"; puppet key return; puppet type "price x 3"; puppet key return; puppet type "12 + 30"; sleep 1; shot calculator-typed
says 120 && says 42 && pass "the answers stand beside the lines" || { fail "the answers stand beside the lines"; tree 120 | tail -60; }
puppet key return; puppet type "7 x 8"; stop && pass "quits right after a line" || fail "quits right after a line"
grep -q "7 x 8" "$SHEETS" 2>/dev/null && pass "the last line is in the file" || { fail "the last line is in the file"; head -c 400 "$SHEETS"; }
start "opens it again" --run tool.tally; sleep 1; says 120 && says 56 && pass "the sheet comes back" || fail "the sheet comes back"; shot calculator-again
puppet move 400 300; rest "the Calculator open, at rest" 5; stop || fail "quits with the Calculator"
for k in shots.enabled shots.folder; do defaults delete $D $k; done; osascript -e 'tell application "TextEdit" to quit saving no' >/dev/null 2>&1; rm -rf "$T" "$HOME/probe/page.txt"
