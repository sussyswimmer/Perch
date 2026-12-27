# Temporary: the key to speak, held and let go, with the let-go seen and not seen.
# group KEY-OF-DICTATION KEY-OF-SWOOP : Perch anew with these keys
group() {
  section "Dictation by $1, Swoop by $2"; quit; defaults write $D dictation.key "$1"; defaults write $D swoop.talkKey "$2"; start; closewin; pkill -x KeyboardSetupAssistant; open -a TextEdit; sleep 1; FACE=pill; echo "  in front: $(puppet front)"
}
usual() { held "Dictation $1" $1 0.5; held "Dictation $1" $1 3; held "Dictation $1" $1 20; lost "Dictation $1" $1 3 eaten; held "Dictation $1 after it" $1 3; }
hands() { # hands NAME HOW END : a tap, a sentence, a while, then END
  local t u0 s0 i on=1 end late k; next; u0=$(unseen); s0=$(sentences); t=$(now); touch "$W/held"; mic hold rightCommand "$WAY" "$W/held" "$2" > "$W/held.txt" & k=$!
  sleep 0.13; rm -f "$W/held"; wait $k; DOWN=$(part down); UP=$(part up); sleep 0.8; afplay "$W/$WORD.aiff"
  for i in 1 2 3 4 5 6 7 8; do sleep 0.5; grep " pill " "$EV" | tail -1 | grep -q "Listening.*Return" || on=0; done
  local u1=$(unseen); end=$(now); $3; waitev "$end" 15 " pill (Done|Copied|none)"; sleep 0.7; late=$(calc "$(since "$end" | grep " pill " | head -1 | cut -d' ' -f1)-$end")
  judge "a tap goes on without the key, $1" "$(since "$t" | grep -q "Listening.*Return" && echo 1 || echo 0)" "$(some "$late")" "$(both $on "$(is $((u1-u0)) "$4")" "$(is $(( $(sentences)-s0 )) 1)")" "down $(calc "$UP-$DOWN") s, $(part eaten) eaten, listening all the while $on, noticed by itself $((u1-u0)), over ${late:-NEVER} s after the end, sentences $(( $(sentences)-s0 )), $WORD, $(since "$t" | grep " pill " | cut -d' ' -f3- | tr '\n' ';' | cut -c1-220)"; quiet || puppet key esc
}
again() { touch "$W/held"; mic hold rightCommand "$WAY" "$W/held" - > "$W/held2.txt" & sleep 0.13; rm -f "$W/held"; wait $!; }
# asleep : Perch does not answer for a while, macOS leaves its tap out, and the key comes up meanwhile. dozes : the same, but the key stays down and the sentence comes after
asleep() { next; local ready=$(is "$(front)" TextEdit); WAIT=30 take rightCommand 3 asleep "$WORD"; local on=$(grep '^asleep' "$W/held.txt"); echo "  $on"
  judge "macOS leaves the tap out and the key comes up: the words are written" "$(both $ready $LISTENED)" "$(both "$(some "$OFF")" "$(echo "$on" | grep -q 'taps [1-9].* 0 on' && echo 1 || echo 0)")" "$(both "$(within "${LATE:-99}" 0 4)" "$(is "$SAID" 1)")" "$WHY"; over; }
dozes() {
  local ready=$(is "$(front)" TextEdit) k u0 s0 on; next; u0=$(unseen); s0=$(sentences); touch "$W/held" "$W/held.doze"; mic hold rightCommand "$WAY" "$W/held" dozes "$(pid)" > "$W/held.txt" & k=$!
  sleep 1; rm -f "$W/held.doze"; for i in $(seq 1 300); do grep -q '^awake' "$W/held.txt" && break; sleep 0.1; done; sleep 1; afplay "$W/$WORD.aiff"; sleep 0.25; rm -f "$W/held"; wait $k
  DOWN=$(part down); UP=$(part up); OFF=$(part off); on=$(grep '^asleep' "$W/held.txt"); waitev "$UP" 20 " pill (Done|Copied|none)"; sleep 0.7
  END=$(awk -v t="$DOWN" '$1>=t && $2=="pill" { if (/Listening/) on=1; else if (on) { print $1; exit } }' "$EV"); LATE=$(calc "${END:-0}-$UP")
  judge "macOS leaves the tap out while the key stays down: the take goes on" "$ready" "$(both "$(some "$OFF")" "$(echo "$on" | grep -q 'taps [1-9].* 0 on' && echo 1 || echo 0)")" "$(both "$(within "$LATE" -0.03 0.9)" "$(is $(( $(sentences)-s0 )) 1)")" "$on; stopped ${LATE} s after the let-go, noticed by itself $(( $(unseen)-u0 )), sentences $(( $(sentences)-s0 )), $WORD"; quiet; over
}
# speak NAME KEY SECONDS HOW : the same with Swoop, which writes the words down as a request and then says that it has no key
speak() {
  local w asked ate=1 min=-0.03 max=0.7 n=0 got; next; w=$WORD; [ "$4" = eaten ] && { min=0; max=1.2; n=1; }; FACE=box; take "$2" "$3" "$4" "$w"; FACE=pill; [ "$4" = eaten ] && ate=$([ "${EATEN:-0}" -gt 0 ] && echo 1 || echo 0)
  asked=$(since "$T" | grep -c " box .*needs a key"); got=$(puppet find "bring the" 2>/dev/null | head -1 | cut -c1-120)
  judge "Swoop $1, held $3 s" "$LISTENED" "$(both "$(some "$OFF")" $ate)" "$(both "$(within "${LATE:-99}" $min $max)" "$(is $NEW $n)" "$(is "$asked" 1)" "$(echo "$got" | tr '[:upper:]' '[:lower:]' | grep -q "bring the" && echo 1 || echo 0)")" "$WHY; asked $asked times: $got"
  [ -n "$END" ] || { puppet key esc; sleep 0.5; }
}
swoopkey() { settings Swoop > /dev/null; sleep 0.8; speak "$1" "$1" 3 -; speak "$1" "$1" 20 -; speak "$1, the let-go goes by unseen" "$1" 3 eaten; speak "$1 after it" "$1" 3 -; [ -n "${1:-}" ] && shot "swoop-$1"; closewin; open -a TextEdit; sleep 0.8; }
