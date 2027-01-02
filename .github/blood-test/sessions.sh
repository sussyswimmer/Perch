# Temporary: read by app.sh. The window switcher on Command-Tab, pictures from a phone (curl plays the phone),
# and the settings of both and of dictation. Nobody can speak to this Mac, so dictation is only looked at.
front_page() { osascript -e 'tell application "TextEdit" to get name of front window' 2>/dev/null; }
# switch WORDS...: holds Command, presses the keys, lets go
switch() { puppet hold cmd -- "$@"; sleep 1.2; }

section "the window switcher"
pgrep -x Perch >/dev/null && { stop || true; }; rm -f "$L"; puppet move 400 700
for a in TextEdit Preview Calculator; do osascript -e "tell application \"$a\" to quit" >/dev/null 2>&1; done
printf 'one ' > "$HOME/probe/one.txt"; printf 'two ' > "$HOME/probe/two.txt"
open -a TextEdit "$HOME/probe/one.txt"; sleep 2; open -a TextEdit "$HOME/probe/two.txt"; sleep 2; open "$HOME/probe"; sleep 2
"$APP/Contents/MacOS/Perch" --switcher-list > out/switcher-list.txt 2>&1; cat out/switcher-list.txt | cut -c1-160 | head -20
grep -q one.txt out/switcher-list.txt && grep -q two.txt out/switcher-list.txt && pass "the list knows the windows by name" || fail "the list knows the windows by name"
start "runs with the switcher"; rest "the switcher closed, at rest" 5; open -a Finder; sleep 1.5; A=$(count_windows)
switch tab; [ "$(puppet front)" = TextEdit ] && pass "a short Command-Tab brings the last window" || fail "a short Command-Tab brings the last window: $(puppet front)"
W1=$(front_page); puppet hold cmd -- tab tab 2.5 & H=$!; sleep 1.9; B=$(count_windows); puppet windows Perch; shot switcher; wait $H; sleep 1.2
[ "$B" -gt "$A" ] && pass "holding Command shows the windows" || fail "holding Command shows the windows: $A then $B"
W2=$(front_page); echo "pages: $W1 then $W2"; [ "$(puppet front)" = TextEdit ] && [ -n "$W2" ] && [ "$W1" != "$W2" ] && pass "two tabs reach the other window of the same app" || fail "two tabs reach the other window of the same app: $(puppet front)"
[ "$(count_windows)" -le "$A" ] && pass "letting go closes the list" || { fail "letting go closes the list"; puppet windows Perch; }
switch tab 1.2 esc; [ "$(puppet front)" = TextEdit ] && [ "$(front_page)" = "$W2" ] && pass "Escape changes nothing" || fail "Escape changes nothing: $(puppet front), $(front_page)"
puppet key cmd+down; puppet type "free"; sleep 1; in_text free && pass "letters are letters again afterwards" || fail "letters are letters again afterwards"
puppet hold cmd -- tab 2.5 & H=$!; sleep 1.5; kill -9 "$(pid)"; wait $H; sleep 1; open -a TextEdit; sleep 1; puppet key cmd+down; puppet type "after"; sleep 1
in_text after && pass "no key is stuck when Perch is killed with the list open" || fail "no key is stuck when Perch is killed with the list open"
rm -f "$HOME/Library/Logs/DiagnosticReports/"TextEdit*.ips

section "pictures from a phone"
U=http://127.0.0.1:47626; IN="$HOME/Pictures/Perch"; rm -rf "$IN"; defaults write $D carrier.enabled -bool true
heard() { lsof -nP -iTCP:47626 -sTCP:LISTEN 2>/dev/null | grep -q Perch; }
code() { curl -s -m 20 -o out/answer.txt -w '%{http_code}' "$@"; }
# same NAME WANTED COMMAND...: the answer of the server
same() { local name=$1 want=$2 got; shift 2; got=$("$@"); [ "$got" = "$want" ] && pass "$name" || { fail "$name: $got, not $want"; head -c 300 out/answer.txt; echo; }; }
start "runs with the carrier"; for i in $(seq 1 20); do heard && break; sleep 0.5; done
if heard; then
  pass "it listens for the phone"; K=$(defaults read $D carrier.key 2>/dev/null); [ ${#K} -ge 32 ] && pass "it made itself a key" || fail "it made itself a key: ${#K} letters"
  same "the page opens with the key" 200 code "$U/?k=$K"; grep -qi '<html' out/answer.txt || fail "the page is a page"
  same "the page is closed without the key" 403 code "$U/"
  same "no way out of its folder" 404 code --path-as-is "$U/../../../../etc/passwd"
  cp out/switcher.png out/phone.png 2>/dev/null || screencapture -x out/phone.png
  B=$(count_windows); same "a picture is taken" 200 code -X POST --data-binary @out/phone.png "$U/send?k=$K&name=beach.png&batch=a1&n=1"; head -c 200 out/answer.txt; echo
  sleep 0.7; M=$(count_windows); puppet windows Perch; shot carrier-arrival; [ "$M" -gt "$B" ] && pass "the picture arrives on the screen" || fail "the picture arrives on the screen: $B then $M windows"
  cmp -s out/phone.png "$IN/beach.png" && pass "the picture lies in its folder, whole" || { fail "the picture lies in its folder, whole"; ls -la "$IN"; }
  same "a second one is taken" 200 code -X POST --data-binary @out/phone.png "$U/send?k=$K&name=beach.png&batch=a2&n=1"; sleep 1
  ls "$IN"; [ "$(ls "$IN" | wc -l)" -eq 2 ] && pass "the second of a name keeps the first" || fail "the second of a name keeps the first"
  C=$(code -X POST --data-binary @"$HOME/probe/one.txt" "$U/send?k=$K&name=note.png&batch=a3&n=1"); [ "$C" -ge 400 ] && [ "$(ls "$IN" | wc -l)" -eq 2 ] && pass "a file that is no picture is refused ($C)" || fail "a file that is no picture is refused: $C"
  C=$(code -X POST --data-binary @out/phone.png "$U/send?k=wrong&name=x.png&batch=a4&n=1"); [ "$C" -ge 400 ] && [ "$(ls "$IN" | wc -l)" -eq 2 ] && pass "a wrong key is refused ($C)" || fail "a wrong key is refused: $C"
  for i in $(seq 1 24); do [ "$(count_windows)" -le "$B" ] && break; sleep 0.5; done; [ "$(count_windows)" -le "$B" ] && pass "the arrival leaves the screen" || { fail "the arrival leaves the screen"; puppet windows Perch; }
  puppet move 400 700; rest "waiting for the phone, at rest" 10
  stop || fail "quits while it listens"; sleep 1; heard && fail "the port is given back" || pass "the port is given back"
  [ -z "$(ls "${TMPDIR:-/tmp}" | grep '^perch-carrier-')" ] && pass "no half picture is left" || fail "no half picture is left"
else fail "it listens for the phone"; lsof -nP -p "$(pid)" | grep TCP; stop || true; fi

section "their settings"
start "runs for the panes" --run daylight.settings; sleep 1
for name in "Windows" "Dictation" "Carrier" "Portal" "Wheel"; do P=$(where "$name" --exact); [ -n "$P" ] || P=$(where "$name")
  if [ -n "$P" ]; then puppet click $P; sleep 1.5; shot "settings-$name"; tree 120 | head -40; else fail "the settings have $name"; fi
  [ "$name" = Dictation ] && { says "Perch Listen is missing" && pass "dictation says what it lacks" || fail "dictation says what it lacks"; }
done
pgrep -x Perch >/dev/null && pass "the panes open" || fail "the panes open"
defaults delete $D carrier.enabled; stop || fail "quits after the panes"; osascript -e 'tell application "TextEdit" to quit saving no' >/dev/null 2>&1
rm -rf "$IN" "$HOME/probe/one.txt" "$HOME/probe/two.txt"
