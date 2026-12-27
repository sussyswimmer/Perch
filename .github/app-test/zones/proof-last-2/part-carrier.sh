# Temporary: a picture on its way when Carrier is switched off, and when Perch quits.
section "Carrier: ready"
TMP_=$(getconf DARWIN_USER_TEMP_DIR); IN="$HOME/fromphone"; mkdir -p "$IN" "$W/phone"; head -c 40000000 /dev/urandom > "$W/big.bin"
quit; defaults write $D carrier.enabled -bool true; defaults write $D carrier.folder "$IN"; start; closewin; sleep 1; CK=$(defaults read $D carrier.key); echo "key: ${#CK} letters"; mask() { sed "s/$CK/<key>/g"; }
pieces() { find "$TMP_" /tmp/ -maxdepth 1 -name 'perch-carrier-*' -size +0 2>/dev/null | wc -l | tr -d ' '; }
left() { find "$TMP_" /tmp/ -maxdepth 1 -name 'perch-carrier-*' 2>/dev/null | wc -l | tr -d ' '; }
port() { lsof -nP -iTCP:47626 -sTCP:LISTEN 2>/dev/null | sed 1d | wc -l | tr -d ' '; }
flip() { # TEXT: clicks the switch on the line of that text
  local y l; y=$(puppet center "$1" | awk '{print $2}'); l=$(puppet ax | grep AXCheckBox | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk -v y="$y" '{d=$2+$4/2-y; if (d<0) d=-d; if (d<16) {print int($1+$3/2), int($2+$4/2); exit}}'); [ -n "$l" ] && puppet click $l || echo "  no switch for “$1”"
}
send() { : > "$W/ans.txt"; ( curl -s -m 60 --limit-rate 1M -o "$W/ans.txt" -w '%{http_code} after %{time_total} s' --data-binary "@$W/big.bin" "http://127.0.0.1:47626/send?k=$CK&name=slow.jpg" > "$W/code.txt" 2>&1 ) & CURL=$!; sleep 2.5; HAD=$(pieces); GOES=$(kill -0 $CURL 2>/dev/null && echo 1 || echo 0); }
ends() { sleep 1.5; wait $CURL; LEFT=$(left); SAID=$(mask < "$W/ans.txt" | cut -c1-160); CODE=$(mask < "$W/code.txt"); }
gone() { local a i; a=$(now); for i in $(seq 1 60); do alive || break; sleep 0.05; done; calc "$(now)-$a"; }
echo "pieces before: $(left)"

section "Carrier: switched off in the middle"
pane_() { local i; open -a /Applications/Perch.app; for i in 1 2 3 4 5 6 7 8; do sleep 0.6; puppet axpress "$1" --exact --role AXButton >/dev/null 2>&1 && break; done; sleep 0.9; }
pane_ Carrier; send; shot carrier-on; flip "Receive pictures from a phone"; sleep 0.8; O=$(defaults read $D carrier.enabled); ends; shot carrier-off
judge "Carrier switched off leaves nothing behind" "$(both "$GOES" "$(is "$HAD" 1)")" "$(both "$(is "$O" 0)" "$(is "$(port)" 0)")" "$(is "$LEFT" 0)" "pieces $HAD then $LEFT, port $(port)"
judge "and the sender is told why" "$(both "$GOES" "$(is "$HAD" 1)")" "$(is "$O" 0)" "$(both "$(has "$CODE" 503)" "$(has "$SAID" "Carrier was switched off on the Mac. Try again when it is on.")")" "$CODE, $SAID"
flip "Receive pictures from a phone"; sleep 1.5; echo "on again: port $(port)"; closewin

section "Perch quits in the middle"
send; osascript -e "tell application id \"$D\" to quit" > /dev/null 2>&1 & sleep 0.05; Q=$(gone); ends; judge "Perch quit leaves nothing behind" "$(both "$GOES" "$(is "$HAD" 1)")" "$(alive && echo 0 || echo 1)" "$(both "$(is "$LEFT" 0)" "$(within "$Q" 0 2.5)")" "pieces $HAD then $LEFT, gone after $Q s"
judge "and the sender is told that Perch was closed" "$(both "$GOES" "$(is "$HAD" 1)")" "$(alive && echo 0 || echo 1)" "$(both "$(has "$CODE" 503)" "$(has "$SAID" "Perch was closed on the Mac. Try again when it is open.")")" "$CODE, $SAID"
start; closewin; sleep 1; send; kill -TERM "$(pid)"; Q=$(gone); ends; judge "Perch told to end (kill -TERM) leaves nothing behind" "$(both "$GOES" "$(is "$HAD" 1)")" "$(alive && echo 0 || echo 1)" "$(both "$(is "$LEFT" 0)" "$(within "$Q" 0 2.5)")" "pieces $HAD then $LEFT, gone after $Q s, $CODE, $SAID"
start; closewin; sleep 1; osascript -e "tell application id \"$D\" to quit" > /dev/null 2>&1 & sleep 0.05; Q=$(gone); echo "  for comparison, a quit with nothing on its way: $Q s"

section "Carrier: the phone page"
start; closewin; sleep 1; python3 "$Z/slow.py" 47627 3000000 > "$OUT/slow.txt" 2>&1 & SLOW=$!; sleep 0.8
bin/web "http://127.0.0.1:47627/?k=$CK" "$W/phone" 40 > "$W/phone.txt" 2>&1 & PH=$!
ph() { local i; for i in $(seq 1 $(( $1 * 5 ))); do grep -qE "$2" "$W/phone.txt" && return 0; sleep 0.2; done; return 1; }
ph 15 "Carrying it over"; sleep 3; HAD=$(pieces); pane_ Carrier; flip "Receive pictures from a phone"; sleep 3.5; LEFT=$(left); O=$(defaults read $D carrier.enabled); mask < "$W/phone.txt" | cut -c12-220
judge "the phone page says why it stopped" "$(is "$HAD" 1)" "$(is "$O" 0)" "$(both "$(is "$LEFT" 0)" "$(grep -qE "Carrier was switched off on the Mac|with Carrier on" "$W/phone.txt" && echo 1 || echo 0)")" "pieces $HAD then $LEFT, $(tail -1 "$W/phone.txt" | mask | cut -c12-200)"
flip "Receive pictures from a phone"; sleep 1.5; touch "$W/phone/again"; ph 30 "Delivered"; sleep 1.5; mask < "$W/phone.txt" | tail -5 | cut -c12-220; SIZE=$(grep -oE 'sends [0-9]+' "$W/phone.txt" | grep -oE '[0-9]+'); GOT=$(stat -f %z "$IN"/Large* 2>/dev/null | head -1)
judge "switched on again, Try Again sends the picture whole" "$(grep -q "Try Again pressed" "$W/phone.txt" && echo 1 || echo 0)" "$([ -n "$SIZE" ] && echo 1 || echo 0)" "$(is "$SIZE" "$GOT")" "sent $SIZE bytes, arrived ${GOT:-none}: $(ls "$IN" | head -3 | tr '\n' ',')"
touch "$W/phone/done"; sleep 0.6; kill $SLOW $PH 2>/dev/null; for f in "$W/phone/"*.png; do [ -f "$f" ] && cp "$f" "$OUT/$(basename "$f")"; done; closewin
echo "connections left: $(lsof -nP -p "$(pid)" -a -i :47626 2>/dev/null | sed 1d | grep -vc LISTEN)"; quit; defaults write $D carrier.enabled -bool false
