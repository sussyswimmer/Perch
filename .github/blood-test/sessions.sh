# Temporary: read by more.sh. The window switcher on Command-Tab, pictures from a phone (curl plays the phone),
# and the settings of both and of dictation. Nobody can speak to this Mac, so dictation is only looked at.
# switch WORDS...: holds Command, presses the keys, lets go
switch() { puppet hold cmd -- "$@"; sleep 1.2; }
# The windows the switcher has to list, as macOS has them from front to back. order: their numbers. names: apps and titles
on_screen() { puppet windows | sed -nE 's/^(.*) #([0-9]+) "(.*)" layer 0 alpha ([0-9.]+) \[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\]$/\4 \7 \8 \2 \1 "\3"/p' | awk '$1 > 0.01 && $2 >= 120 && $3 >= 80'; }
order() { on_screen | awk '{print $4}' | tr '\n' ' '; }
names() { on_screen | cut -d' ' -f5- | tr '\n' ';'; }
# heap: one window of Finder in front, the page two under it, the page one at the bottom, and nothing else, so that it is
# certain what a key has to reach. N has their numbers, from front to back
heap() {
  local i; open -a TextEdit "$HOME/probe/one.txt"; sleep 1; open -a TextEdit "$HOME/probe/two.txt"; sleep 1; open -a Finder
  for i in $(seq 1 24); do
    sleep 0.25; N=($(order)); [ -n "${N[2]:-}" ] && [ -z "${N[3]:-}" ] && [ "$(puppet front)" = Finder ] || continue
    case "$(names)" in 'Finder "probe";TextEdit "two.txt'*'";TextEdit "one.txt'*'";') sleep 0.5; return 0;; esac
  done
  fail "Finder lies over two.txt over one.txt, and nothing else is open: $(names)"; return 1
}
# Counted and not grep -q: that one leaves at the first match, the writer then dies of the closed pipe, and with pipefail
# the answer is no although the line was there.
list_up() { [ "$(puppet windows Perch | grep -c '" layer 101 ')" -gt 0 ]; }
# look NAME: keeps what there is to see while Command is down. result NAME: reads it afterwards, as cards.py says. MARK is the
# number of the marked card, CARDS says whether they are the windows of macOS in their order, WORDS what they say, FACES what they show
look() { puppet windows > "out/$1.win"; screencapture -x "out/$1-raw.png"; puppet ax $D 14 > "out/$1.tree" 2>/dev/null; }
result() {
  sips -s format bmp "out/$1-raw.png" --out "out/$1.bmp" >/dev/null; sips -Z 1600 "out/$1-raw.png" --out "out/$1.png" >/dev/null
  read -r MARK CARDS WORDS FACES <<<"$(python3 .github/blood-test/cards.py "$1")"; rm -f "out/$1.bmp" "out/$1-raw.png"
}

section "the window switcher"
pgrep -x Perch >/dev/null && { stop || true; }; rm -f "$L"; puppet move 400 700
# The pages have other shapes than the window of Finder, so the width of a card tells whose it is without its name.
shut TextEdit Preview Calculator "System Settings"; close_folders; page "$HOME/probe/one.txt" one 200 90 500 600; page "$HOME/probe/two.txt" two 300 130 600 400; open "$HOME/probe"; sleep 2; heap
"$APP/Contents/MacOS/Perch" --switcher-list > out/switcher-list.txt 2>&1; puppet windows > out/list.win; grep -v '^w' out/switcher-list.txt | cut -c1-160 | head
python3 .github/blood-test/cards.py list 2>&1 && pass "the list has the windows of macOS, from front to back" || fail "the list has the windows of macOS, from front to back"
start "runs with the switcher"; rest "the switcher closed, at rest" 5
heap; switch tab; O=($(order)); echo "one Tab: $(names)"
[ "${O[0]:-}" = "${N[1]:-none}" ] && [ "$(puppet front)" = TextEdit ] && pass "a short Command-Tab brings the last window" || fail "a short Command-Tab brings the last window: $(puppet front), $(names)"
# Command-Tab of macOS would do that too, when Perch sleeps. But it brings all windows of an app, and Perch only the one.
[ "${O[*]:-}" = "${N[1]:-} ${N[0]:-} ${N[2]:-none}" ] && pass "and no other window of its app" || fail "and no other window of its app: $(names)"
puppet key cmd+down; puppet type free; sleep 1; in_text twofree && pass "the letters go to the window that came" || fail "the letters go to the window that came"
# Right after a switch, and slowly: a look after each Tab, so the lines tell which of the two was not counted.
N=($(order)); puppet hold cmd -- tab 4.0 tab 4.0 & H=$!; (sleep 1.6; look slow-1) & A=$!; (sleep 6; look slow-2) & B=$!; wait $H $A $B; sleep 1.2; O=($(order)); WAS=$(names)
result slow-1; [ "${MARK:-none}" != none ] && pass "holding Command shows the windows" || fail "holding Command shows the windows"
[ "$CARDS" = same ] && pass "the cards are the windows of macOS, from front to back" || fail "the cards are the windows of macOS, from front to back: $CARDS"
[ "$MARK" = 2 ] && pass "the first Tab marks the window behind the front one" || fail "the first Tab marks the window behind the front one: $MARK"
result slow-2; [ "$MARK" = 3 ] && pass "the next Tab marks the one after it" || fail "the next Tab marks the one after it: $MARK"
[ "${O[0]:-}" = "${N[2]:-none}" ] && pass "letting go brings the marked window" || fail "letting go brings the marked window: $WAS"
# The same as fast as a hand does it: the second Tab can come before the list is there.
heap; echo "in front for macOS: $(puppet front)"; puppet hold cmd -- tab tab 4.0 & H=$!; (sleep 2.2; look switcher) & A=$!; wait $H $A; sleep 1.2; O=($(order))
result switcher; [ "$MARK" = 3 ] && pass "two quick Tabs mark the third window" || fail "two quick Tabs mark the third window: $MARK"
[ "${O[0]:-}" = "${N[2]:-none}" ] && [ "$(puppet front)" = TextEdit ] && pass "two tabs reach the other window of the same app" || fail "two tabs reach the other window of the same app: $(puppet front), $(names)"
# The app has another window over the one that was chosen: it stays under Finder, and the keys go to the one that came.
[ "${O[*]:-}" = "${N[2]:-} ${N[0]:-} ${N[1]:-none}" ] && pass "and the app's window above it stays where it was" || fail "and the app's window above it stays where it was: $(names)"
puppet key cmd+down; puppet type last; sleep 1; in_text onelast && pass "the letters go to that window and not to its neighbour" || fail "the letters go to that window and not to its neighbour"
[ "${MARK:-none}" != none ] && ! list_up && pass "letting go closes the list" || { fail "letting go closes the list: the marked card was ${MARK:-none}"; puppet windows Perch; }
# The same from the command line, which says how the window came: "alone", or with the others when macOS has no such call.
heap; V=$(within 30 "$APP/Contents/MacOS/Perch" --switcher-go "${N[2]:-0}" 2>&1); C=$?; sed 's/^/go: /' <<<"$V" | cut -c1-120 | head -6; O=($(order))
[ $C = 0 ] && [ "${O[*]:-}" = "${N[2]:-} ${N[0]:-} ${N[1]:-none}" ] && pass "--switcher-go brings the one window" || fail "--switcher-go brings the one window: it ended with $C, $(names)"
heap; puppet hold cmd -- tab 2.5 esc 2.0 & H=$!; sleep 1.6; list_up && UP=open || UP=closed; sleep 2.2; list_up && UP="$UP, then open" || UP="$UP, then closed"; wait $H; sleep 1.2; O=($(order))
[ "$UP" = "open, then closed" ] && [ "${O[*]:-}" = "${N[*]:-none}" ] && [ "$(puppet front)" = Finder ] && pass "Escape changes nothing" || fail "Escape changes nothing: the list was $UP, $(puppet front), $(names)"
open -a TextEdit "$HOME/probe/one.txt"; sleep 1; puppet key cmd+down; puppet type back; sleep 1; { in_text onelastback || in_text oneback; } && pass "letters are letters again afterwards" || fail "letters are letters again afterwards"
puppet hold cmd -- tab 3.0 & H=$!; sleep 1.5; list_up && UP=open || UP=closed; P=$(pid); [ -n "$P" ] && kill -9 "$P"; wait $H; sleep 1; open -a TextEdit "$HOME/probe/one.txt"; sleep 1; puppet key cmd+down; puppet type after; sleep 1
[ "$UP" = open ] && in_text after && pass "no key is stuck when Perch is killed with the list open" || fail "no key is stuck when Perch is killed with the list open: the list was $UP"
# Names and pictures of windows need Screen Recording. macOS 26 asks once more at the first picture, so the first look is for its question.
allow kTCCServiceScreenCapture; start "runs with the switcher and Screen Recording"; heap; switch tab 3.0 esc; allow_screen 3
heap; puppet hold cmd -- tab 5.5 & H=$!; (sleep 3; look switcher-seen) & A=$!; wait $H $A; sleep 1.2; result switcher-seen
[ "$CARDS $WORDS" = "same named" ] && pass "the list knows the windows by name" || fail "the list knows the windows by name: $CARDS $WORDS"
[ "$FACES" = pictured ] && pass "the cards show the windows" || fail "the cards show the windows: $FACES"
stop || fail "quits after the switcher"
rm -f "$HOME/Library/Logs/DiagnosticReports/"TextEdit*.ips

section "pictures from a phone"
U=http://127.0.0.1:47626; IN="$HOME/Pictures/Perch"; rm -rf "$IN"; defaults write $D carrier.enabled -bool true
heard() { [ "$(lsof -nP -iTCP:47626 -sTCP:LISTEN 2>/dev/null | grep -c Perch)" -gt 0 ]; }
code() { curl -s -m 20 -o out/answer.txt -w '%{http_code}' "$@"; }
# same NAME WANTED COMMAND...: the answer of the server
same() { local name=$1 want=$2 got; shift 2; got=$("$@"); [ "$got" = "$want" ] && pass "$name" || { fail "$name: $got, not $want"; head -c 300 out/answer.txt; echo; }; }
start "runs with the carrier"; for i in $(seq 1 20); do heard && break; sleep 0.5; done
if heard; then
  pass "it listens for the phone"; K=$(defaults read $D carrier.key 2>/dev/null); [ ${#K} -ge 32 ] && pass "it made itself a key" || fail "it made itself a key: ${#K} letters"
  same "the page opens with the key" 200 code "$U/?k=$K"; grep -qi '<html' out/answer.txt && grep -qF "data-key=\"$K\"" out/answer.txt && pass "the page is a page and knows the key" || fail "the page is a page and knows the key"
  C=""; for f in line-field.js jetbrains-mono.woff2 icon.png "manifest.webmanifest?k=$K"; do C="$C$(code "$U/$f") $([ -s out/answer.txt ] && echo full || echo empty), "; done
  [ "$C" = "200 full, 200 full, 200 full, 200 full, " ] && pass "what the page needs comes too" || fail "what the page needs comes too: $C"
  same "the page is closed without the key" 403 code "$U/"
  # With the right key, or the key alone could be why nothing comes.
  same "no way out of its folder" 404 code --path-as-is "$U/../../../../etc/passwd?k=$K"
  cp out/switcher.png out/phone.png 2>/dev/null || screencapture -x out/phone.png
  B=$(count_windows); same "a picture is taken" 200 code -X POST --data-binary @out/phone.png "$U/send?k=$K&name=beach.png&batch=a1&n=1"; head -c 200 out/answer.txt; echo
  sleep 0.7; M=$(count_windows); puppet windows Perch; shot carrier-arrival; [ "$M" -gt "$B" ] && pass "the picture arrives on the screen" || fail "the picture arrives on the screen: $B then $M windows"
  cmp -s out/phone.png "$IN/beach.png" && pass "the picture lies in its folder, whole" || { fail "the picture lies in its folder, whole"; ls -la "$IN"; }
  same "a second one is taken" 200 code -X POST --data-binary @out/phone.png "$U/send?k=$K&name=beach.png&batch=a2&n=1"; sleep 1
  ls "$IN"; [ "$(ls "$IN" | wc -l)" -eq 2 ] && pass "the second of a name keeps the first" || fail "the second of a name keeps the first"
  C=$(code -X POST --data-binary @"$HOME/probe/one.txt" "$U/send?k=$K&name=note.png&batch=a3&n=1"); [ "$C" -ge 400 ] && [ "$(ls "$IN" | wc -l)" -eq 2 ] && pass "a file that is no picture is refused ($C)" || fail "a file that is no picture is refused: $C"
  C=$(code -X POST --data-binary @out/phone.png "$U/send?k=wrong&name=x.png&batch=a4&n=1"); [ "$C" -ge 400 ] && [ "$(ls "$IN" | wc -l)" -eq 2 ] && pass "a wrong key is refused ($C)" || fail "a wrong key is refused: $C"
  for i in $(seq 1 24); do [ "$(count_windows)" -le "$B" ] && break; sleep 0.5; done; [ "$M" -gt "$B" ] && [ "$(count_windows)" -le "$B" ] && pass "the arrival leaves the screen" || { fail "the arrival leaves the screen"; puppet windows Perch; }
  puppet move 400 700; rest "waiting for the phone, at rest" 10
  same "a name with folders in it is taken" 200 code -X POST --data-binary @out/phone.png "$U/send?k=$K&name=..%2F..%2Fevil.png&batch=a5&n=1"
  [ -f "$IN/evil.png" ] && [ ! -e "$HOME/evil.png" ] && [ ! -e "$HOME/Pictures/evil.png" ] && pass "and stays in the folder" || { fail "and stays in the folder"; ls "$IN" "$HOME/Pictures"; }; sleep 6
  stop || fail "quits while it listens"; sleep 1; heard && fail "the port is given back" || pass "the port is given back"
  [ -z "$(ls "${TMPDIR:-/tmp}" | grep '^perch-carrier-')" ] && pass "no half picture is left" || fail "no half picture is left"
else fail "it listens for the phone"; lsof -nP -p "$(pid)" | grep TCP; stop || true; fi

section "their settings"
settings_box() { box "$(puppet windows Perch | grep '"Perch Settings" layer 0 ' | head -1)"; }
# pane NAME: clicks the row in the sidebar. The list is longer than the window, and a click on a row out of sight would go to
# the desktop behind it, so first the wheel turns until the row lies in the window. Then the row has to be the chosen one.
# When the wheel does nothing that is a FAIL of its own, and the row is pressed, so that the page is seen all the same
pane() {
  local x y w h cx cy d i; read -r x y w h <<<"$(settings_box)"; [ -n "${h:-}" ] || { echo "the settings are not on the screen"; return 1; }
  for i in 0 1 2 3 4 5 6; do
    read -r cx cy <<<"$(where "$1" --exact --role AXGroup)"; [ -n "${cy:-}" ] || { echo "the sidebar has no row $1"; return 1; }
    d=0; { [ "$cy" -lt $((y + 105)) ] || [ "$cy" -gt $((y + h - 25)) ]; } && d=$((y + h / 2 - cy)) || break
    puppet scroll $((x + 120)) $((y + h / 2)) $d; sleep 1
  done
  echo "$1: the row is at $cx $cy, the window at $x $y $w $h, after $i turns of the wheel"
  if [ "$d" = 0 ]; then puppet click "$cx" "$cy"; else fail "the wheel brings the row $1 into sight"; puppet axpress "$1" --exact --role AXGroup; fi
  sleep 1.5; [ "$(puppet find "$1" --exact --role AXGroup | grep -c ' value="1"')" -gt 0 ]
}
# drawn CARD: whether something is to be seen on the card of an arrival, above its name. The picture may take a moment
drawn() {
  local x y w h i; read -r x y w h <<<"$(box "$(puppet find "$1" --exact | grep -E ' 1[0-9]{2}x1[0-9]{2}\]' | head -1)")"
  case "${h:-}" in ''|*[!0-9]*) echo "there is no card $1"; return 1;; esac
  for i in 1 2 3 4 5 6; do
    screencapture -x -R "$((x+20)),$((y+20)),$((w-40)),60" out/card.png
    python3 .github/blood-test/pixels.py shades out/card.png >out/card.txt 2>&1 && break; sleep 0.5
  done
  echo "the card of $1 at $x $y $w $h: $(cat out/card.txt), after $i looks"; python3 .github/blood-test/pixels.py shades out/card.png >/dev/null 2>&1
}
# pane_says: what stands beside the sidebar, as one line
pane_says() {
  puppet ax $D 24 | perl -ne 'BEGIN { $x = shift } $on = /"Perch Settings"/ if /^\S/; next unless $on && /^ +AX(.*) \[(-?\d+),/ && $2 >= $x + 240; $t = $1; print "$1 | " if $t =~ /^(?:StaticText|Button|CheckBox|PopUpButton|Slider|TextField|Image|Group)\S*(?: (?:desc|value)=| )"([^"]+)"/' "$(settings_box | cut -d' ' -f1)"
}
start "runs for the panes" --run daylight.settings; sleep 1; SEEN=0
while IFS='|' read -r -u 3 name words; do
  if pane "$name"; then ROW=chosen; else ROW="not chosen"; fi
  read -r X Y W H <<<"$(settings_box)"; [ -n "${H:-}" ] && puppet move $((X + W - 60)) $((Y + 40)); sleep 0.5; shot "settings-$name"; T=$(pane_says); echo "$name says: $(cut -c1-900 <<<"$T")"
  case "$T" in *"$words"*) [ "$ROW" = chosen ] && { SEEN=$((SEEN + 1)); pass "the settings have $name"; } || fail "the settings have $name: the row is $ROW";; *) fail "the settings have $name: the row is $ROW, and nothing says $words";; esac
  [ "$name" = Dictation ] && case "$T" in *"Perch Listen is missing from this copy of Perch."*) pass "dictation says what it lacks";; *) fail "dictation says what it lacks";; esac
  # Without its picture a card is one even gray, and says its name all the same.
  [ "$name" = Portal ] && for card in Courier Signal Comet Clay Glass; do
    drawn "$card" && pass "the card of $card has its picture" || fail "the card of $card has its picture"
  done
  # The foot of a long page has never been seen either.
  [ -n "${H:-}" ] && { puppet scroll $((X + 540)) $((Y + H / 2)) -6000; sleep 1; shot "settings-$name-foot"; }
done 3<<'P'
Windows|Show windows on ⌘ Tab
Dictation|Speech Model
Carrier|Receive pictures from a phone
Portal|Show each arrival on the whole screen
Wheel|Wheel while you drag a file
P
pgrep -x Perch >/dev/null && [ $SEEN = 5 ] && pass "the panes open" || fail "the panes open: $SEEN of 5"
defaults delete $D carrier.enabled; stop || fail "quits after the panes"; shut TextEdit
rm -rf "$IN" "$HOME/probe/one.txt" "$HOME/probe/two.txt"
