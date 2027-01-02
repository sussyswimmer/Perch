# Temporary: read by more.sh. Pictures of the screen from the key to the file, marking one up, pinning one,
# and the Calculator: what is typed, what it answers, and that the last line outlives a quick end.
# What can only be seen is read from the picture itself by pixels.py.
section "pictures of the screen"
T="$HOME/probe/taken"; rm -rf "${T:?}"; mkdir -p "$T"; pgrep -x Perch >/dev/null && { stop || true; }; rm -f "$L"
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$T"; defaults write $D launcher.enabled -bool true
allow kTCCServiceScreenCapture
# macOS asks once a month whether an app may still see the screen. Here it was asked just now.
G="$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist"; mkdir -p "${G%/*}"
/usr/libexec/PlistBuddy -c "Add :$D dict" -c "Add :$D:kScreenCaptureApprovalLastAlerted date $(date -v+300d '+%a %b %d %T %Z %Y')" -c "Add :$D:kScreenCaptureApprovalLastUsed date $(date -v+300d '+%a %b %d %T %Z %Y')" -c "Add :$D:kScreenCapturePrivacyHintDate date $(date -v+300d '+%a %b %d %T %Z %Y')" "$G" 2>&1 | head -2
size() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel/ {printf "%s%s", s, $2; s="x"}'; }
newest() { ls -t "$T" | head -1; }
files() { ls "$T" | wc -l | tr -d ' '; }
pixels() { python3 .github/blood-test/pixels.py "$@"; }
# full NAME: the screen with all its pixels, which shot makes smaller
full() { screencapture -x "bin/$1.png"; }
answered() { [ -z "$(questions)" ] || allow_screen; }
# framed SECONDS: waits for the card with the picture that was taken. A question over the card is answered first.
framed() { local i; for i in $(seq 1 $(($1 * 4))); do [ -n "$(where Annotate --exact)" ] && { answered; return 0; }; sleep 0.25; done; return 1; }
# aside: the pointer on the bare desktop. The card stays as long as the pointer is on it.
aside() { puppet move 200 880; }
no_card() { local i; aside; for i in $(seq 1 "${1:-60}"); do [ -z "$(where Annotate --exact)" ] && return 0; sleep 0.25; done; return 1; }
# press NAME: clicks a button, and says so when it is not there
press() { local c; answered; c=$(where "$1" --exact); [ -n "$c" ] && { puppet click $c; return 0; }; echo "no button $1"; return 1; }
# kept: Save on the card, and F is the new file
kept() { F=""; press Save || return 1; sleep 1.5; F=$(newest); [ -n "$F" ]; }
# grab ROW: chooses a way to take a picture in the launcher
grab() { open -a TextEdit; sleep 1; ask "$1"; puppet key return; gone; sleep 1.2; }
# covered: a window of Perch as large as the screen lies over everything
covered() { listed "layer [0-9]{3,} .*\[0,0 $((${WHOLE%x*} / K))x$((${WHOLE#*x} / K))\]"; }
page "$HOME/probe/page.txt" "a page to look at " 213 78 660 432
# macOS asks at the first picture all the same, and its question lies over the card and its buttons. So one picture is
# taken for the question alone. The line says whether the picture waits for the answer: then the card is not there yet.
start "runs for a first picture" --run shot.full; [ -n "$(where Annotate --exact)" ] && C=there || C="not there"
echo "the card is $C, and macOS asks: $(questions | grep . || echo nothing)"; shot capture-first; allow_screen 3
[ "$C" = there ] || { framed 8 && echo "the card came after the answer" || echo "no card after the answer either"; }
plutil -p "$G" 2>/dev/null | grep -A5 -i perch | tr -s ' \n' ' ' | cut -c1-400; echo; stop || fail "quits after a first picture"; rm -f "${T:?}"/*
WHOLE=$(screencapture -x out/whole.png; size out/whole.png); K=$(screencapture -x -R0,0,100,100 bin/k.png; size bin/k.png); K=$((${K%x*} / 100)); [ "$K" -ge 1 ] || K=1; echo "the screen: $WHOLE, $K pixels per point"
start "takes the whole screen" --run shot.full
if framed 8; then
  pass "the card shows what was taken"; shot capture-card; no_card && pass "the card goes by itself" || fail "the card goes by itself"
else fail "the card shows what was taken"; shot capture-nothing; tail -5 out/err.txt; fi
stop || fail "quits after a picture"; rm -f "${T:?}"/*; start "takes the whole screen again" --run shot.full
if framed 8; then
  FRAMED=$SECONDS; kept && KEPT=yes || KEPT=no; echo "file: $F $(size "$T/$F")"
  [ -n "$F" ] && [ "$(size "$T/$F")" = "$WHOLE" ] && pass "the file holds the whole screen" || fail "the file holds the whole screen: $(size "$T/$F"), not $WHOLE"
  # Without Save it goes too, but only after eight seconds.
  no_card 20; C=$((SECONDS - FRAMED)); [ $KEPT = yes ] && [ $C -le 6 ] && [ -z "$(where Annotate --exact)" ] && pass "the card goes after Save" || fail "the card goes after Save: Save was there: $KEPT, and $C seconds went by"
else fail "the card shows the next picture"; shot capture-nothing; fi
N=$(files); grab "screenshot area"; covered && C=yes || C=no; [ $C = yes ] && pass "an area is chosen over the whole screen" || { fail "an area is chosen over the whole screen"; puppet windows Perch; }
# A cover alone could lie over the live screen. So the page moves away under it, and where it was it must still be seen.
puppet move 500 400; sleep 0.5; shot capture-area; full still; place TextEdit 613 300 660 432 && M=yes || M=no; sleep 0.5; full later
[ $C = yes ] && [ $M = yes ] && pixels same bin/still.png bin/later.png "$K" 233 150 360 140 && pass "the screen stands still for an area" || { fail "the screen stands still for an area: a cover $C, the page moved $M"; shot capture-moved; }
puppet key esc; sleep 1
[ $C = yes ] && ! covered && [ -z "$(where Annotate --exact)" ] && [ "$(files)" = "$N" ] && pass "Escape takes no picture" || { fail "Escape takes no picture"; puppet windows Perch; }
grab "screenshot area"; puppet drag 400 300 800 600 0.8; if framed 6; then
  kept; S1=$(size "$T/$F"); echo "area: $F $S1"
  near "${S1%x*}" $((400 * K)) && near "${S1#*x}" $((300 * K)) && pass "an area is as large as it was drawn" || fail "an area is as large as it was drawn: ${S1:-no file}"
  [ "$(files)" -eq $((N + 1)) ] && pass "no file writes over another" || fail "no file writes over another: $(ls "$T")"
else fail "an area gives a picture"; shot capture-area-nothing; puppet key esc; fi
place TextEdit 213 78 660 432; no_card; open -a TextEdit; sleep 1; W=$(front_of TextEdit); echo "$W"; read -r WX WY WW WH <<<"$(box "$W")"; full plain
grab "screenshot window"; aside; sleep 0.8; full dark; puppet move $((WX + WW / 2)) $((WY + WH / 2)); sleep 0.8; full chosen; shot capture-window
# The dark and the light over the live screen are as strong as in the Swift app.
pixels veil bin/plain.png bin/dark.png bin/chosen.png "$K" $((WX + 8)) $((WY + 28)) 130 24 && pass "the chosen window is light and the rest dark, as much as they should be" || fail "the chosen window is light and the rest dark, as much as they should be"
N=$(files); puppet click $((WX + WW / 2)) $((WY + WH / 2))
if framed 6; then
  kept; [ "$(files)" -eq $((N + 1)) ] && [ "$(size "$T/$F")" = "$((WW * K))x$((WH * K))" ] && pass "a window is taken without its shadow" || fail "a window is taken without its shadow: $(size "$T/$F") for ${WW}x${WH}"
  [ -n "$F" ] && cp "$T/$F" out/window.png
else fail "a click takes the window"; puppet key esc; fi

section "marking a picture"
# on X Y: a point of the picture, which is 500 by 400 points, as a place on the screen
on() { echo $((IX + $1 * IW / 500)) $((IY + $2 * IH / 400)); }
marked() { seen "Screenshot with $1 marks"; }
# edit: takes a picture of an area, opens it with Annotate, finds where it lies in the editor and draws an arrow
edit() {
  no_card; grab "screenshot area"; puppet drag 400 300 900 700 0.8; framed 6 || { fail "a picture to mark"; shot capture-nothing; puppet key esc; return 1; }
  press Annotate; sleep 2; answered; shot capture-editor; read -r IX IY IW IH <<<"$(box "$(puppet find "Screenshot with" 2>/dev/null | head -1)")"
  [ -n "${IH:-}" ] && [ -n "$(where Arrow --exact)" ] || { fail "Annotate opens the picture"; puppet windows Perch; puppet find "Screenshot with"; return 1; }
  echo "the picture is at $IX $IY, ${IW}x$IH"; press Arrow; sleep 0.5; puppet drag $(on 50 50) $(on 170 170) 0.6; sleep 0.5
}
if edit; then
  pass "Annotate opens the picture"; marked 1 && pass "a pull draws an arrow" || { fail "a pull draws an arrow"; puppet find "Screenshot with"; puppet at $(on 50 50); }
  press Text; sleep 0.3; puppet click $(on 190 100); sleep 0.5; puppet type "Marked"; sleep 1; shot capture-marked
  marked 2 && pass "a click begins words" || { fail "a click begins words"; puppet find "Screenshot with"; }
  puppet key esc; sleep 0.5; marked 2 && pass "Escape ends the words and nothing else" || { fail "Escape ends the words and nothing else"; puppet windows Perch; }
  rm -f "${T:?}"/*; puppet key cmd+s; sleep 2; F=$(newest)
  [ -n "$F" ] && pass "Command-S saves the marked picture" || fail "Command-S saves the marked picture"
  [ -z "$(where Arrow --exact)" ] && pass "the editor closes when the picture is saved" || { fail "the editor closes when the picture is saved"; shot capture-unsaved; }
  if [ -n "$F" ]; then
    cp "$T/$F" out/marked.png; [ "$(size out/marked.png)" = "$((500 * K))x$((400 * K))" ] && pass "the marked picture keeps its size" || fail "the marked picture keeps its size: $(size out/marked.png)"
    pixels marks out/marked.png "$K" 0 0 && pass "the arrow and the words are in the file" || fail "the arrow and the words are in the file"
  else fail "the arrow and the words are in the file: no file"; fi
fi
# Done keeps the marked picture as the latest one: the card shows it again, and that is what is pinned.
if edit; then
  press Done && sleep 1.5 && [ -z "$(where Arrow --exact)" ] && pass "Done closes the editor" || fail "Done closes the editor"
  framed 4 && pass "the card shows the marked picture" || fail "the card shows the marked picture"
fi
no_card; grab "pin last screenshot"; aside; sleep 1; shot capture-pin; full pin; P=$(puppet windows Perch | grep ' "" layer 3 ' | head -1); echo "the pin: ${P:-none}"
read -r PX PY PW PH <<<"$(box "$P")"; [ "${PW:-}x${PH:-}" = 500x400 ] && pass "the last picture is pinned" || { fail "the last picture is pinned"; puppet windows Perch; }
# It came from the editor and from no place on the screen, so it stands in the middle of what menu bar and Dock leave free.
ROOM=$(puppet screens | sed -nE '1s/.*\(.*, ([0-9]+)\.0\) visible \((-?[0-9]+)[0-9.]*, (-?[0-9]+)[0-9.]*, ([0-9]+)[0-9.]*, ([0-9]+)[0-9.]*\).*/\1 \2 \3 \4 \5/p'); read -r SH RX RY RW RH <<<"$ROOM"; echo "the screen is ${SH:-?} high, free of it from below: $ROOM"
[ -n "${RH:-}" ] && near "${PX:-}" $((RX + RW / 2 - 250)) && near "${PY:-}" $((SH - RY - RH / 2 - 200)) && pass "the pin stands in the middle" || fail "the pin stands in the middle"
[ -n "$P" ] && pixels arrow bin/pin.png "$K" "$PX" "$PY" && pass "the pin has the arrow that Done kept" || fail "the pin has the arrow that Done kept"
stop && [ -n "$P" ] && pass "quits with a pin on the screen" || fail "quits with a pin on the screen"; [ -n "$P" ] && [ "$(count_windows)" = 0 ] && pass "nothing of it is left" || fail "nothing of it is left"
"$APP/Contents/MacOS/Perch" --freeze-check out > out/freeze.txt 2>&1; C=$?; cut -c1-160 out/freeze.txt | head -12
[ $C = 0 ] && grep -q "PASS still" out/freeze.txt && pass "a still has every pixel of its screen" || fail "a still has every pixel of its screen: code $C"

section "the Calculator"
TALLY="$SUP/tally"; rm -rf "${TALLY:?}"
around() { puppet windows | grep '" layer 0 ' | head -4; puppet ax $D 14 | cut -c1-170 | sed -n '/^AXWindow.*"Calculator/,$p' | head -45; }
# The answers are drawn by the text view and are in no tree, here as in the Swift app. So they are read as a person gets
# them out: Copy with Answers, and the last word of each line.
answers() { printf nothing | pbcopy; puppet key shift+cmd+c; sleep 0.8; pbpaste | awk 'NF {printf "%s%s", s, $NF; s = " "}'; }
# answer WHAT WANT TOTAL
answer() {
  local got total; got=$(answers); total=$(puppet value Total --exact --role AXButton 2>/dev/null)
  [ "$got" = "$2 $3" ] && [ "$total" = "$3" ] && pass "$1" || { fail "$1: copied \"$got\", total \"$total\", not \"$2\" and $3"; pbpaste | head -8; echo; around; }
}
# over: the windows of all apps that lie over the Calculator, among those that do not float. infront: none does, and it is there
over() { puppet windows | grep '" layer 0 ' | grep -v ' alpha 0 ' | sed '/^Perch .*"Calculator"/,$d'; }
infront() { listed '"Calculator" layer 0 ' && [ -z "$(over)" ]; }
# heaping SECONDS: the app in front for macOS and the upper windows from front to back, a line for each change
heaping() {
  local now last="" began=$SECONDS
  while [ $((SECONDS - began)) -lt "$1" ]; do
    now="$(puppet front): $(puppet windows | grep '" layer 0 ' | grep -v ' alpha 0 ' | head -3 | sed 's/ layer .*//' | tr '\n' ';')"
    [ "$now" = "$last" ] || echo "after $((SECONDS - began))s in front $now"; last=$now; sleep 0.2
  done
}
heaping 8 > bin/heap.txt & HEAP=$!
start "opens the Calculator" --run tool.tally; sleep 1; shot calculator; puppet windows Perch | grep '" layer 0 '; wait $HEAP; cat bin/heap.txt
[ "$(title_of Perch)" = Calculator ] && pass "the sheet has its name" || { fail "the sheet has its name: $(title_of Perch)"; around; }
infront && pass "the Calculator lies in front of the other windows" || { fail "the Calculator lies in front of the other windows"; around; }
puppet type "price = 40"; puppet key return; puppet type "price x 3"; puppet key return; puppet type "12 + 30"; sleep 1; shot calculator-typed
answer "the lines have their answers" "40 120 42" 162
# Where the answers stand, and their grounds: only the answer under the pointer has one.
read -r TX TY TW TH <<<"$(box "$(puppet find Sheet --exact --role AXTextArea 2>/dev/null | head -1)")"; read -r AX AY AW AH <<<"$(box "$(puppet find "Width of the answers" 2>/dev/null | head -1)")"
if [ -n "${TH:-}" ] && [ -n "${AH:-}" ]; then
  echo "the sheet is at $TX $TY, ${TW}x$TH, its answers from $AX"; puppet move $((TX + 200)) $((TY + 250)); sleep 1; full sheet
  ROWS=$(pixels rows bin/sheet.png "$K" $((TX + 4)) $((AX + AW / 2)) $((TX + TW)) "$TY" $((TY + TH))) && pass "the answers stand beside the lines" || fail "the answers stand beside the lines; over the sheet lies: $(over | grep . || echo nothing)"; echo "$ROWS"
  Y=$(sed -n 's/^answers at *//p' <<<"$ROWS"); SECOND=$(awk '{print $2}' <<<"$Y")
  if [ -n "$SECOND" ]; then
    LIT=$(pixels lit bin/sheet.png "$K" $((AX + AW + 9)) $Y); [ "$LIT" = none ] && pass "no answer has a ground while the pointer is in the text" || fail "no answer has a ground while the pointer is in the text: $LIT"
    puppet move $((AX + 100)) "$SECOND"; sleep 1; full sheet; shot calculator-hover; puppet at $((AX + 100)) "$SECOND"
    LIT=$(pixels lit bin/sheet.png "$K" $((AX + AW + 9)) $Y); [ "$LIT" = 2 ] && pass "the answer under the pointer has a ground" || fail "the answer under the pointer has a ground: $LIT, not 2"
  else fail "an answer to point at"; fi
  aside
else fail "the sheet and its column of answers are in the tree"; around; fi
puppet key return; puppet type "7 x 8"; stop && pass "quits right after a line" || fail "quits right after a line"
grep -q "7 x 8" "$TALLY/sheets.json" 2>/dev/null && pass "the last line is in the file" || { fail "the last line is in the file"; head -c 400 "$TALLY/sheets.json"; }
start "opens it again" --run tool.tally; sleep 1; shot calculator-again; answer "the sheet comes back" "40 120 42 56" 218
# Perch has run for a while now, and a click lays the page over the sheet. The launcher brings the sheet in front again and
# gives it the keys, as Copy with Answers shows, while TextEdit stays the app in front.
puppet click 300 400; sleep 1; case "$(over)" in *'"page.txt'*) C=over;; *) C="not over";; esac
puppet key opt+space; sleep 1.5; puppet type sums; sleep 1.5; shot calculator-ask; puppet key return; sleep 2
[ $C = over ] && infront && pass "the launcher brings the Calculator in front of the page" || { fail "the launcher brings the Calculator in front of the page, which was $C it"; around; }
[ "$(puppet front)" = TextEdit ] && pass "TextEdit stays the app in front" || fail "TextEdit stays the app in front: $(puppet front)"
answer "the Calculator has the keys again" "40 120 42 56" 218; shot calculator-front
# The small form keeps the title and has another name for VoiceOver. It floats, 340 by 300 points large at first.
form() { [ "$(puppet find "$1" --exact --role AXWindow 2>/dev/null | grep -c .)" -gt 0 ] && listed "\"Calculator\" layer $2 .* $3\\]"; }
press "Open as Scratchpad"; sleep 1.5; shot calculator-small; form "Calculator Scratchpad" 3 340x300 && pass "it becomes the Scratchpad" || { fail "it becomes the Scratchpad"; puppet windows Perch; around; }
press "Open in Full Window" && sleep 1.5 && form Calculator 0 780x500 && pass "and the full window again" || { fail "and the full window again"; puppet windows Perch; around; }
aside; rest "the Calculator open, at rest" 5; stop || fail "quits with the Calculator"
for k in shots.enabled shots.folder launcher.enabled; do defaults delete $D $k; done; shut TextEdit; rm -rf "${T:?}" "$HOME/probe/page.txt"
