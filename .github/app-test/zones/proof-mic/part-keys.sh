# Temporary: the key to speak, held and let go, with the let-go shown to Perch and not shown. HOW of a let-go: gone (Perch's taps are off just then), told (the same, and Perch hears of it), password (a password field has the keyboard).
# group KEY-OF-DICTATION KEY-OF-SWOOP : Perch anew with these keys
group() {
  section "Dictation by $1, Swoop by $2"; quit; defaults write $D dictation.key "$1"; defaults write $D swoop.talkKey "$2"; begin; FACE=pill; pkill -x KeyboardSetupAssistant; text; echo "  in front: $(front)"
}
usual() { held "Dictation $1" $1 3; lost "Dictation $1" $1 3 gone; held "Dictation $1 after it" $1 3; lost "Dictation $1" $1 3 told; }
hands() { # hands NAME HOW END NEW : a tap, a sentence, a while, then END. NEW: let-gos that Perch noticed by itself
  local t u0 s0 i on=1 end late k ready u1; next; text && ready=1 || ready=0; u0=$(unseen); s0=$(sentences); t=$(now); touch "$W/held"; mic hold rightCommand "$WAY" "$W/held" "$2" "$(pid)" > "$W/held.txt" & k=$!
  sleep 0.13; rm -f "$W/held"; wait $k; DOWN=$(part down); UP=$(part up); EATEN=$(part eaten); sleep 0.8; afplay "$W/$WORD.aiff"
  for i in 1 2 3 4 5 6 7 8; do sleep 0.5; grep " pill " "$EV" | tail -1 | grep -q "Listening.*Return" || on=0; done
  local what=$(did "$2") said="$(tell)"; u1=$(unseen); end=$(now); $3; waitev "$end" 15 " pill (Done|Copied|none)"; sleep 0.7; late=$(since "$end" | grep " pill " | head -1 | cut -d' ' -f1); [ -n "$late" ] && late=$(calc "$late-$end")
  judge "a tap goes on without the key, $1" "$(both $ready "$(within "$(calc "$UP-$DOWN")" 0 0.28)" "$(since "$t" | grep -q "pill Listening" && echo 1 || echo 0)")" "$(both "$(some "$late")" "$what")" "$(both $on "$(is $((u1-u0)) "$4")" "$(is $(( $(sentences)-s0 )) 1)")" "${said}down $(calc "$UP-$DOWN") s, listening all the while $on, noticed by itself $((u1-u0)), over ${late:-NEVER} s after the end, sentences $(( $(sentences)-s0 )), $WORD, $(since "$t" | grep " pill " | cut -d' ' -f3- | tr '\n' ';' | cut -c1-220)"; quiet || puppet key esc
}
again() { touch "$W/held"; mic hold rightCommand "$WAY" "$W/held" - > "$W/held2.txt" & sleep 0.13; rm -f "$W/held"; wait $!; }
# speak NAME KEY SECONDS HOW : the same with Swoop, which writes the words down as a request and then says that it has no key
speak() {
  local w asked max=0.7 n=0 got; next; w=$WORD; case "$4" in *gone|*told) max=1.2; n=1 ;; esac; FACE=box; take "$2" "$3" "$4" "$w"; FACE=pill
  asked=$(since "$T" | grep -c " box .*needs a key"); got=$(puppet find "$w" 2>/dev/null | grep -i "bring" | head -1 | cut -c1-120)
  judge "Swoop $1, held $3 s, $4" "$LISTENED" "$(both "$(some "$OFF")" "$(did "$4")")" "$(both "$(within "${LATE:-99}" -0.03 99)" "$(within "${PAST:-99}" -1 $max)" "$(is $NEW $n)" "$(is "$asked" 1)" "$(some "$got")")" "$(tell)$WHY; asked $asked times: $got"
  [ -n "$END" ] || { puppet key esc; sleep 0.5; }
}
swoopkey() { settings Swoop > /dev/null; sleep 0.8; speak "$1" "$1" 3 -; speak "$1" "$1" 3 gone; speak "$1 after it" "$1" 3 -; shot "swoop-$1"; closewin; }
# limit : the let-go never comes and macOS itself goes on saying that the key is down. After ten minutes the microphone goes off, and nothing is asked
limit() {
  local s asked; FACE=box; WAIT=1 take controlOption 2 eaten -; FACE=pill; echo "  $WHY, eaten ${EATEN:-0}"; s=$(mic signs | grep controlOption)
  local from=$UP till=$((SECONDS+625)); END=""; while [ $SECONDS -lt $till ]; do waitev "$from" 20 " box none" || continue; from=$(now); sleep 1.5; case "$(grep " box " "$EV" | tail -1)" in *" box none") END=$(grep " box " "$EV" | tail -1 | cut -d' ' -f1); break ;; esac; done; asked=$(since "$DOWN" | grep -cE " box .*(Writing|needs a key)"); local s2=$(mic signs | grep controlOption)
  judge "Swoop, a key that macOS goes on calling down" "$LISTENED" "$(both "$([ "${EATEN:-0}" -gt 0 ] && echo 1 || echo 0)" "$(echo "$s" | grep -q M && echo 1 || echo 0)")" "$(both "$(within "$(calc "${END:-0}-$DOWN")" 598 612)" "$(is "$asked" 0)")" "macOS:$s; at the end:$s2; it stopped listening $(calc "${END:-0}-$DOWN") s after the key went down, asked $asked times, $(since "$DOWN" | grep " box " | cut -d' ' -f3- | tr '\n' ';')"
  mic let controlOption hid; sleep 0.5; settings Swoop > /dev/null; sleep 0.8; speak "controlOption after ten minutes" controlOption 3 -; closewin
}
