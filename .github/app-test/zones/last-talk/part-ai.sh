# Temporary: the bar under an AI answer in the launcher.
BARS="$OUT/bars.jsonl.txt"; : > "$BARS"
askai() { # askai WORD [SECONDS] : a new question, and the bar watched for that long
  lclose; lopen || return 1; puppet type "?${1}"; sleep 0.5; hand barwatch "${2:-8}" > "$BARS.now" & WATCH=$!; sleep 0.2; puppet key return
}
# bars : what the bar went through, with the time since the stub had the question
bars() { python3 - "$BARS.now" "$EV" "$1" <<'P'
import json,sys
ev=[json.loads(l) for l in open(sys.argv[2])]; s=[e for e in ev if e["kind"]=="stream" and e["said"]==sys.argv[3]]
if not s: print("the service was not asked"); sys.exit()
t=s[-1]["t"]; end=[e for e in ev if e["kind"] in("stream over","hung up") and e.get("n")==s[-1]["n"]]
b=[json.loads(l) for l in open(sys.argv[1])]
print(" > ".join("%+.1f [%s] %s"%(x["t"]-t,x["text"],x["name"]) for x in b)+(" ; the answer ended at %+.1f (%s)"%(end[0]["t"]-t,end[0]["kind"]) if end else " ; no end seen"))
P
}
part_ai() {
  need part_ai || return
  section "AI answers in the launcher: the bar"
  local b w i ok
  askai short 6; sleep 2.2; shot ai-writing 580 240 770 500; wait $WATCH; b=$(bars short); w=$(hand bar 300); cat "$BARS.now" >> "$BARS"; shot ai-answer 580 240 770 500
  ok=$(python3 "$Z/course.py" "$b")
  judge "hands off: Stop while it writes, then what can be done with the answer" 1 $(( $(has "$b" "ended at") && $(has "$w" "Two and two are four.") )) $ok "$b"
  puppet axpress "Continue in Chat" | cut -c1-90; sleep 0.6; w=$(hand bar); puppet type "more"; sleep 0.4; i=$(hand bar); judge "Continue in Chat: the field says so and has the keyboard" 1 $(has "$w" "In Chat") $(( $(has "$w" "Reply to Claude") && $(has "$i" "field “more”") )) "$w then $i"; shot ai-continue 580 240 770 500; puppet key cmd+a delete
  room 30 refused || return; askai refused 6; wait $WATCH; b=$(bars refused); w=$(hand bar 300); shot ai-refused 580 240 770 500; judge "a refused key: Stop, then Ask by itself" $(has "$b" "[Stop") $(has "$w" "did not accept the API key") $(has "${b##*> }" "[Ask") "$b"
  room 60 stop || return; local word; for word in long burst burst; do askai $word 7; sleep 2.6; puppet axpress Stop --role AXButton | cut -c1-70; i=$?; sleep 0.4; w=$(hand bar); wait $WATCH; b=$(bars $word); echo "  0.4 s after Stop: ${w%% name*}"; puppet type "again"; sleep 0.3; puppet key return; sleep 3; local u; u=$(hand bar 200)
    judge "Stop in a $word answer: the bar changes, stays so, and the next question is answered" $(has "$b" "[Stop") $(has "$b" "hung up") $(( $(no $(has "${w%% name*}" Stop)) && $(no $(has "${b##*> }" "[Stop")) && $(has "$u" "The second answer.") )) "$b; then: $u"; done; shot ai-stopped 580 240 770 500
  room 30 typing || return; askai long 9; sleep 1.5; local t="what about the letters of the next question"; eye keys "$t" 0.5; w=$(eye field); shot ai-typing 580 240 770 500; judge "typing while an answer comes in loses no letter" $(has "$(hand bar)" Stop) 1 $(is "$w" "$t") "the field: “${w}”"; puppet axpress Stop --role AXButton | cut -c1-60; sleep 0.4; puppet key return; sleep 1.5; judge "and Return after Stop asks it, with every letter" $(is "$w" "$t") 1 $(has "$(tail -5 "$EV")" "\"words\": [\"$t\"]") ""; kill $WATCH 2>/dev/null; lclose
  room 20 leave || return; wopen WinB "Beta:200,700,300,200"; for i in 1 2 3; do lclose; lopen; puppet type "?long"; sleep 0.4; local a; a=$(nasks); puppet key return; puppet click 340 820; sleep 1.2; judge "a click elsewhere right after the question closes the launcher, $i" 1 $(( $(nasks) > a )) $(eye shown && echo 0 || echo 1) "in front $(puppet front)"; done; pkill -x WinB
}
