# Temporary: long answers in the launcher. How long Perch stands still, how soon Stop works, whether all of it is there.
cputime() { ps -o cputime= -p "$(pid)" | python3 -c "
import sys
t=0
for x in sys.stdin.read().strip().replace('-',':').split(':'): t=t*60+float(x or 0)
print(t)"; }
# kindev KINDS WORD : how many such lines the service wrote for a question, and when the last was
kindev() { python3 - "$EV" "$1" "$2" <<'P'
import json,sys
e=[x for x in map(json.loads,open(sys.argv[1])) if x["kind"] in sys.argv[2].split("|") and x.get("said")==sys.argv[3]]
print("%d %.3f"%(len(e),e[-1]["t"]) if e else "0 0")
P
}
many() { kindev "$1" "$2" | cut -d' ' -f1; }
# openask WORD : opens the launcher and asks, without reading anything from Perch
openask() { local a i; a=$(nasks); puppet key alt+space; sleep 0.8; puppet type "?$1"; sleep 0.7; puppet key return; for i in $(seq 1 30); do [ "$(nasks)" -gt "$a" ] && return 0; sleep 0.1; done; echo "  “$1” was not asked"; return 1; }
# freed SECONDS : until the main thread of Perch answers, three times in a row
freed() { local i ok=0; for i in $(seq 1 $(($1*4))); do sleep 0.25; if [ -f /tmp/busy ]; then ok=0; else ok=$((ok+1)); [ $ok -ge 3 ] && return 0; fi; done; return 1; }
# sentall WORD SECONDS BEFORE : until the service has sent all of it once more than BEFORE
sentall() { local i; for i in $(seq 1 $(($2*4))); do [ "$(many "stream over|hung up" "$1")" -gt "$3" ] && return 0; sleep 0.25; done; return 1; }
sum() { python3 -c "print($1)"; }
# long1 WORD SECONDS WAIT LIMIT NAME : one answer from the first piece until Perch is free again. LIMIT in hundredths of a second
long1() {
  local w=$1 n0 c0 c1 fr m a b c f end="THEEND${1//[a-z]/}" came=1; n0=$(many "stream over|hung up" "$w"); c0=$(cputime)
  openask "$w" || { v VOID "$5, $w: not asked"; return 1; }
  sleep $(( $2 / 2 )); shot "$5-$w-writing" 580 240 770 500; sentall "$w" $(( $2 + 20 )) "$n0"; sleep 0.4
  if freed "$3"; then fr=$(now); else fr=1e10; came=0; fi; c1=$(cputime); shot "$5-$w-end" 580 240 770 500; f="$OUT/$(printf %03d $N)-$5-$w-end.png"
  m=$(python3 "$Z/measure.py" "$EV" /tmp/stalls.txt "$w" "$(sum "$c1-$c0")" "$fr"); read -r a b c <<< "$(echo "$m" | head -1)"
  echo "MEASURE $5 $(echo "$m" | tail -1)"
  judge "$5, $w: Perch does not stand still for more than $4 hundredths of a second" $SEES $(( $(num "$a" -1) >= 0 )) $(( $(num "$a" 9999) <= $4 && came == 1 )) "longest $a, together $b, free $c after the last piece"
  if [ $came = 0 ]; then echo "  Perch is stopped by the test"; force; hstart; puppet key cmd+w; return 1; fi
  m=$(letters "$f"); judge "$5, $w: the end shows" 1 $(( $(num "$a" -1) >= 0 )) $(has "$m" "$end") "$(echo "$m" | tail -c 170)"
  puppet key alt+space; sleep 0.6
}
# stop1 WORD SECONDS : a click with the mouse on Stop so long after the first piece
stop1() {
  local w=$1 n0 t0 t1 e got b i sx sy; read -r sx sy <<< "$STOPAT"; n0=$(many "hung up" "$w"); openask "$w" || { v VOID "Stop, $w: not asked"; return 1; }
  puppet move $sx $sy; sleep "$2"; t0=$(now); puppet click $sx $sy; t1=$(now); for i in $(seq 1 120); do [ "$(many "hung up" "$w")" -gt "$n0" ] && break; sleep 0.25; done
  read -r e got <<< "$(kindev "hung up" "$w")"; [ "$e" -gt "$n0" ] || got=$(sum "$t1+30"); got=$(sum "int(($got-$t0)*100)"); shot "stop-$w-$2" 580 240 770 500
  if freed 30; then b=$(guard 20 bin/hand bar 90); else b="(Perch does not answer)"; fi; echo "MEASURE Stop in $w after $2 s: the answer ended $got hundredths of a second after the click began, the click itself took $(sum "int(($t1-$t0)*100)")"
  judge "Stop after $2 s of $w ends it at once" 1 1 $(( e > n0 && got <= 80 && $(has "$b" "Paste Answer") && $(no $(has "${b%% name*}" Stop)) )) "$got hundredths of a second, then $b"
  case "$b" in "(Perch"*) force; hstart; puppet key cmd+w ;; *) puppet key alt+space; sleep 0.6 ;; esac
}
long_over() { pkill -x WinB; rm -f /tmp/stall; cp /tmp/stalls.txt "$OUT/stalls.txt"; kill -CONT $ASKER; lclose; }
part_long() {
  need part_long || return
  section "long answers in the launcher, $VERSION"; local b x y f
  # nothing reads the windows of Perch meanwhile: that would be work for it which no person makes
  kill -STOP $ASKER; quit || force; sleep 0.5; hstart || { kill -CONT $ASKER; return; }; puppet key cmd+w; sleep 0.5; pkill -x WinA; wopen WinB "Beta:100,700,300,300"; touch /tmp/stall; sleep 0.5; touch /tmp/nap; sleep 2; SEES=$(awk '$2>=0.5 && $2<1.5{n++} END{print (n==1)}' /tmp/stalls.txt); echo "a standstill of 0.6 s made on purpose is seen: $SEES ($(tail -3 /tmp/stalls.txt | tr '\n' ' '))"
  long1 lines100 3 40 50 alone; long1 lines300 9 40 50 alone; long1 lines600 18 40 50 alone
  room 120 "3000 lines" && long1 plain3000 38 45 100 alone
  # from here on the windows are read as well, so Perch keeps what VoiceOver would need up to date
  room 60 "Stop" || { long_over; return; }
  openask slow100; sleep 2.5; STOPAT=$(guard 15 bin/puppet center Stop --role AXButton); echo "Stop lies at $STOPAT; $(guard 10 bin/hand bar 60)"; shot stop-place 580 240 770 500
  if [ $SHORT = 0 ]; then # a finished part of an answer that still comes in can be selected and copied
    eye say "nothing yet"; puppet drag 640 330 1000 400 0.5; sleep 0.3; shot select-writing 580 240 770 500; puppet key cmd+c; sleep 0.5; eye get > "$OUT/selected-writing.txt"; judge "words can be selected while the answer still comes in" $(has "$(guard 10 bin/hand bar 20)" Stop) 1 $(python3 "$Z/part_of.py" "$OUT/selected-writing.txt" "$OUT/answer-slow100.txt" 8) "copied: $(tr '\n' '/' < "$OUT/selected-writing.txt" | cut -c1-150)"; fi
  puppet key alt+space; sleep 0.8
  if [ -n "$STOPAT" ]; then stop1 slow100 3; stop1 lines600 5; stop1 lines600 14; room 60 "Stop in 3000 lines" && stop1 plain3000 12; [ $SHORT = 1 ] || { room 60 "Stop in 3000 lines" && stop1 plain3000 30; }; else v VOID "Stop: its place was not found"; fi
  [ $SHORT = 0 ] || { long_over; return; }
  room 90 "Copy and Paste" || { long_over; return; }
  long1 lines600 18 40 60 read
  openask lines300; sentall lines300 25 "$(many "stream over" lines300)"; freed 20; b=$(guard 20 bin/hand bar 60); eye say "nothing yet"; puppet axpress "Copy" --role AXButton | tail -1 | cut -c1-80; sleep 0.5; eye get > "$OUT/copied.txt"
  judge "Copy gives the whole answer" $(has "$b" "Paste Answer") $(no $(is "$(cat "$OUT/copied.txt")" "nothing yet")) $(cmp -s "$OUT/copied.txt" "$OUT/answer-lines300.txt" && echo 1 || echo 0) "$(num "$(wc -c < "$OUT/copied.txt" | tr -d ' ')") of $(num "$(wc -c < "$OUT/answer-lines300.txt" | tr -d ' ')") bytes; $b"
  # the finished answer is one text again: a drag goes over code and words
  eye say "nothing yet"; puppet drag 640 330 1000 600 0.6; sleep 0.3; shot select-done 580 240 770 500; puppet key cmd+c; sleep 0.5; eye get > "$OUT/selected-done.txt"; y=$(grep -c "" "$OUT/selected-done.txt"); judge "a drag in the finished answer selects over many lines" $(has "$b" "Paste Answer") $(no $(is "$(cat "$OUT/selected-done.txt")" "nothing yet")) $(( y > 5 )) "$y lines: $(tr '\n' '/' < "$OUT/selected-done.txt" | cut -c1-120)"
  puppet key cmd+return; sleep 1.5; guard 15 bin/words test.WinB > "$OUT/pasted.txt"; judge "Paste Answer puts the whole answer into the app in front" $(has "$b" "Paste Answer") $(has "$(head -c 60 "$OUT/pasted.txt")" "Here is the") $(python3 "$Z/part_of.py" "$OUT/pasted.txt" "$OUT/answer-lines300.txt" all) "$(num "$(wc -c < "$OUT/pasted.txt" | tr -d ' ')") bytes, in front $(puppet front): $(tail -c 60 "$OUT/pasted.txt")"
  part_links; long_over
}
# a link to a file does nothing, one to a page opens it, while the answer comes in and after it
spotof() { hand read "$1" | python3 -c "
import re,sys
m=re.search(r'“[^”]*%s[^”]*” at (\d+),(\d+) (\d+)x(\d+)'%sys.argv[1],sys.stdin.read())
if m: x,y,w,h=map(int,m.groups()); print(580+x+w//2,240+y+h//2)" "$2"; }
part_links() {
  local r x y fx fy calc hit when i; lclose
  for when in writing done; do
    room 40 links || return; openask links; [ $when = done ] && sleep 15 || sleep 2; shot "links-$when" 580 240 770 500; r="$OUT/$(printf %03d $N)-links-$when.png"; read -r fx fy <<< "$(spotof "$r" OPENFILE)"; read -r x y <<< "$(spotof "$r" OPENPAGE)"; echo "  the links lie at $fx,$fy and $x,$y"
    [ -n "$fy" ] && puppet click $fx $fy; sleep 1.8; calc=$(pgrep -x Calculator | wc -l | tr -d ' '); hit=$(grep -c '"page": "link"' "$EV"); [ -n "$y" ] && puppet click $x $y; for i in $(seq 1 28); do [ "$(grep -c '"page": "link"' "$EV")" -gt "$hit" ] && break; sleep 0.25; done
    judge "links while it is $when: the file does not open, the page does" $(( ${#fy} > 0 && ${#y} > 0 )) $(( $(grep -c '"page": "link"' "$EV") > hit )) $(is "$calc" 0) "Calculator open: $calc"
    pkill -x Calculator; pkill -x Safari; sleep 0.6; lclose; done
}
