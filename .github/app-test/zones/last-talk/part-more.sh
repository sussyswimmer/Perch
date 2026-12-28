# Temporary: answers that end badly, code inside of code, Chinese and Japanese, Stop before the first word, the launcher closed meanwhile, a long talk.
# typed WORD : asks in the launcher as it stands now
typed() { local a i; a=$(nasks); puppet type "$1"; sleep 0.4; puppet key return; for i in $(seq 1 30); do [ "$(nasks)" -gt "$a" ] && return 0; sleep 0.1; done; echo "  “$1” was not asked"; return 1; }
# full WORD SECONDS : asks it in a fresh launcher and waits for its end
full() { local n; lclose; n=$(many "stream over" "$1"); openask "$1" || return 1; sentall "$1" "$2" "$n" || { echo "  “$1” has no end"; return 1; }; freed 20; }
# lowest FILE WORD : how far down a word stands in a picture of the launcher. The bar begins at 435
lowest() { guard 25 bin/hand read "$1" | python3 -c "
import re,sys
y=[int(m[2])+int(m[3]) for m in re.finditer(r'“([^”]*)” at \d+,(\d+) \d+x(\d+)',sys.stdin.read()) if sys.argv[1] in m[1].replace(' ','')]
print(max(y) if y else 0)" "$2"; }
part_more() {
  need part_more || return
  section "answers that end badly, and other hard ones, $VERSION"; local b w f y n i t got; pkill -x WinA; wopen WinB "Beta:100,700,300,300"; touch /tmp/stall
  # an answer that breaks off: the reason has to show above the bar, whether it comes at once or a moment after the last words
  for w in half halfnow; do room 30 $w || break
    full $w 20 && got=1 || got=0; sleep 0.7; shot "more-$w" 580 240 770 500; f="$OUT/$(printf %03d $N)-more-$w.png"; b=$(guard 20 bin/hand bar 400); y=$(lowest "$f" "Claudestopped"); [ "$y" = 0 ] && y=$(lowest "$f" "Overloaded")
    judge "$w: the reason why it broke off shows above the bar" $(has "$b" "Claude stopped: Overloaded") $got $(( y > 0 && y < 432 )) "it stands down to $y, the bar begins at 435; $(echo "$b" | tail -c 120)"; done
  # code inside of code
  full nested 20 && got=1 || got=0; shot more-nested 580 240 770 500; guard 20 bin/hand bar 5000 > "$OUT/shown-nested.txt"; b=$(cat "$OUT/shown-nested.txt")
  judge "an answer that shows how code is written keeps the ticks inside of it" $(has "$b" 'print("hi")') $got $(has "$b" '```python') "$(grep -c '^```' "$OUT/shown-nested.txt") lines with ticks: $(tr '\n' '/' < "$OUT/shown-nested.txt" | tail -c 170)"
  [ $SHORT = 0 ] || { rm -f /tmp/stall; lclose; return; }
  judge "nested: all of it shows, the table too" $(has "$b" "Paste Answer") $got $(num "$(python3 "$Z/shown.py" "$OUT/shown-nested.txt" "$OUT/answer-nested.txt" 2>/dev/null)") "$(num "$(wc -c < "$OUT/answer-nested.txt" | tr -d ' ')") bytes"
  # it ends in the middle of a word, in code that was never closed
  full open 15 && got=1 || got=0; shot more-open 580 240 770 500; b=$(guard 20 bin/hand bar 200); judge "an answer cut off in the middle of a word shows to its last letter" $(has "$b" "Paste Answer") $got $(( $(has "$b" "let b = 2") && $(has "$b" "let na …") )) "$(echo "$b" | tail -c 120 | tr '\n' '/')"
  # Chinese, Japanese and Korean
  if room 45 asian; then t=$(cputime); : > /tmp/stalls.txt; full asian 40 && got=1 || got=0; t=$(sum "$(cputime)-$t"); shot more-asian 580 240 770 500; f="$OUT/$(printf %03d $N)-more-asian.png"; guard 20 bin/hand bar 100000 > "$OUT/shown-asian.txt"; b=$(cat "$OUT/shown-asian.txt"); echo "MEASURE asian: processor time $t s, longest standstill $(sort -k2 -n /tmp/stalls.txt | tail -1 | cut -d' ' -f2)"
    judge "Chinese and Japanese: all of it shows" $(has "$b" "Paste Answer") $got $(( $(num "$(python3 "$Z/shown.py" "$OUT/shown-asian.txt" "$OUT/answer-asian.txt" 2>/dev/null)") && $(has "$(letters "$f")" THEEND777) )) "$(num "$(wc -c < "$OUT/answer-asian.txt" | tr -d ' ')") bytes"
    eye say "nothing yet"; puppet axpress "Copy" --role AXButton >/dev/null; sleep 0.5; eye get > "$OUT/copied-asian.txt"; judge "Chinese and Japanese: Copy gives all of it" $(has "$b" "Paste Answer") $(no $(is "$(cat "$OUT/copied-asian.txt")" "nothing yet")) $(cmp -s "$OUT/copied-asian.txt" "$OUT/answer-asian.txt" && echo 1 || echo 0) "$(num "$(wc -c < "$OUT/copied-asian.txt" | tr -d ' ')") bytes"; fi
  # Stop before the first word, and another question at once
  if room 40 "Stop before the first word"; then lclose; n=$(many "hung up" late); openask late; STOPAT=$(guard 15 bin/puppet center Stop --role AXButton); b=$(guard 10 bin/hand bar 80); [ -n "$STOPAT" ] && puppet click $STOPAT; sleep 0.3; w=$(guard 10 bin/hand bar 80); typed short; for i in $(seq 1 40); do guard 10 bin/hand bar 80 | grep -q "Paste Answer" && break; sleep 0.2; done; sleep 2.2; got=$(guard 10 bin/hand bar 200); shot more-stopped-first 580 240 770 500
    judge "Stop before the first word, then another question at once" $(( $(has "$b" "[Stop]") && $(no $(has "$b" "late words")) )) $(( $(many "hung up" late) > n || $(has "$w" "Stopped.") )) $(( $(has "$w" "Stopped.") && $(no $(has "${w%% name*}" Stop)) && $(has "$got" "Two and two are four.") && $(no $(has "$got" "late")) )) "then ${w##*words: }, at the end $got"; fi
  # the launcher closed while an answer comes in, and opened again
  if room 40 "closed meanwhile"; then lclose; n=$(many "hung up" lines600); openask lines600; sleep 3; b=$(guard 10 bin/hand bar 80); puppet key alt+space; sleep 0.8; w=$(shows); for i in $(seq 1 20); do [ "$(many "hung up" lines600)" -gt "$n" ] && break; sleep 0.2; done; full short 15 && got=1 || got=0; f=$(guard 10 bin/hand bar 300); shot more-reopened 580 240 770 500
    judge "closed while an answer comes in, then opened again" $(( $(has "$b" "[Stop]") && $(has "$b" value) )) $(( w == 0 && got == 1 )) $(( $(many "hung up" lines600) > n && $(has "$f" "Two and two are four.") && $(no $(has "$f" value)) )) "the service was let go $(( $(many "hung up" lines600)-n )) times, then $f"; fi
  # keys typed while an answer comes in stay in the field, and Return then asks nothing
  if room 40 "typing meanwhile"; then lclose; n=$(many "stream over" slow100); openask slow100; sleep 1; i=$(nasks); puppet type "short"; puppet key return; sleep 0.5; b=$(guard 10 bin/hand bar 40); sentall slow100 25 "$n"; freed 10; w=$(( $(nasks)-i )); puppet key return; sleep 4.5; got=$(guard 10 bin/hand bar 120)
    judge "a question typed while an answer comes in waits in the field" $(has "$b" "[Stop]") 1 $(( $(has "$b" "field “short”") && w == 0 && $(has "$got" "Two and two are four.") )) "asked meanwhile $w times, $b; then $got"; fi
  rm -f /tmp/stall; lclose; pkill -x WinB
}
# talk_ WORD SECONDS LIMIT NAME : one more question in the same talk, measured
talk_() { local n c0 c1 fr=1e10 m a b c; n=$(many "stream over|hung up" "$1"); c0=$(cputime); typed "$1" || { v VOID "$4: not asked"; return; }; sentall "$1" $(( $2+20 )) "$n"; sleep 0.4; freed 30 && fr=$(now); c1=$(cputime); shot "$4-end" 580 240 770 500
  m=$(python3 "$Z/measure.py" "$EV" /tmp/stalls.txt "$1" "$(sum "$c1-$c0")" "$fr"); read -r a b c <<< "$(echo "$m" | head -1)"; echo "MEASURE $4 $(echo "$m" | tail -1)"
  judge "$4: Perch does not stand still for more than $3 hundredths of a second" $SEES $(( $(num "$a" -1) >= 0 )) $(( $(num "$a" 9999) <= $3 )) "longest $a, together $b"; judge "$4: the end shows" 1 1 $(has "$(letters "$OUT/$(printf %03d $N)-$4-end.png")" "THEEND${1//[a-z]/}") "messages sent along: $(grep '"kind": "ask"' "$EV" | tail -1 | grep -o '"messages": [0-9]*')"; }
part_talk() {
  need part_talk || return
  section "a finished answer just under 1000 lines, and the talk goes on, $VERSION"; kill -STOP $ASKER; quit || force; hstart || { kill -CONT $ASKER; return; }; puppet key cmd+w; sleep 0.5; pkill -x WinA; wopen WinB "Beta:100,700,300,300"; : > /tmp/stalls.txt; touch /tmp/stall; sleep 0.5; touch /tmp/nap; sleep 2; SEES=$(awk '$2>=0.5 && $2<1.5{n++} END{print (n>=1)?1:0}' /tmp/stalls.txt); echo "a standstill made on purpose is seen: $SEES"
  local n; n=$(many "stream over" lines950); full lines950 60; sleep 1; shot talk-950 580 240 770 500; python3 "$Z/measure.py" "$EV" /tmp/stalls.txt lines950 0 "$(now)" > /tmp/m.txt; n=$(num "$(cut -d' ' -f1 /tmp/m.txt | head -1)" 9999); echo "MEASURE alone $(tail -1 /tmp/m.txt)"
  judge "950 lines: Perch does not stand still for more than 50 hundredths of a second" $SEES $(( n < 9999 )) $(( n <= 50 )) "longest $n"; judge "950 lines: the end shows" 1 1 $(has "$(letters "$OUT/$(printf %03d $N)-talk-950.png")" THEEND950) ""
  puppet axpress "Continue in Chat" --role AXButton | tail -1 | cut -c1-80; sleep 0.6; room 50 "the talk goes on" && talk_ lines301 10 50 talk-second; room 50 "a third answer" && talk_ lines302 10 50 talk-third
  cp /tmp/stalls.txt "$OUT/stalls-talk.txt"; rm -f /tmp/stall; kill -CONT $ASKER; lclose; pkill -x WinB
}
# what Perch does half a minute after its start, when the day's look for a new version is due
part_due() {
  section "half a minute after the start, $VERSION"; quit || force; defaults delete $D updates.checkedAt 2>/dev/null; hstart || return; [ "${1:-}" = closed ] && nt closeall >/dev/null; : > /tmp/stalls.txt; touch /tmp/stall; sleep 21; guard 25 sudo sample "$(pid)" 9 2 -mayDie -file "$OUT/sample-due.txt" > /dev/null 2>&1; rm -f /tmp/stall; cp /tmp/stalls.txt "$OUT/stalls-due.txt"
  echo "MEASURE the day's look for a new version: longest standstill $(sort -k2 -n /tmp/stalls.txt | tail -1), looked: $(defaults read $D updates.checkedAt 2>&1 | tail -1)"; defaults write $D updates.checkedAt -float "$(date +%s)"
}
