# The key to speak: held as always, right after the start, briefly and long, and with a let-go that Perch is not shown. Then a web page,
# with a field and without. Whether the microphone is on is asked of macOS, not of Perch.
EV="$OUT/events.txt"; LV="$OUT/live.txt"; : > "$EV"; : > "$LV"; SAY="$WORDS"
since() { awk -v t="$1" '$1+0>=t+0' "$EV"; }
# waitev T SECONDS WORDS : until the watcher writes a line with these words
waitev() { local n=$(( ${2%.*} * 9 )); while :; do since "$1" | grep -qE "$3" && return 0; n=$((n-1)); [ $n -gt 0 ] || return 1; sleep 0.08; done; }
# onat T : when the microphone went on, at T or later. offat T : when it went off after that. live : what it is now
KIND=microphone; KIND0=microphone
onat() { awk -v t="$1" -v k="$KIND" '$1+0>=t+0 && $2==k && $3=="on" {print $1; exit}' "$LV"; }
offat() { [ -n "$1" ] && awk -v t="$1" -v k="$KIND" '$1+0>=t+0 && $2==k && $3=="off" {print $1; exit}' "$LV"; }
live() { grep " $KIND " "$LV" | tail -1 | cut -d' ' -f3; }
bubble() { grep " pill " "$EV" | tail -1 | cut -d' ' -f3-; }
piece() { grep "^$1" "$W/held.txt" | head -1 | awk '{print $2}'; }
last() { grep "^$1" "$W/held.txt" | tail -1 | awk '{print $2}'; }
sentences() { mic doc | tr '[:upper:]' '[:lower:]' | grep -o "bring the" | wc -l | tr -d ' '; }
next() { WORD=${SAY%% *}; SAY="${SAY#* } $WORD"; }
keep() { cat "$W/err.log" >> "$OUT/perch-err.log" 2>/dev/null; : > "$W/err.log"; }
unseen() { grep -c "let go unseen" "$W/err.log" 2>/dev/null; true; }
# begin : Perch with the test's part in it. It comes back once Perch answers, so what follows is the first the new Perch is asked
begin() {
  local i t; defaults write $D didFirstRun -bool true; t=$(now)
  open --env "DYLD_INSERT_LIBRARIES=$PWD0/bin/gap.dylib" -a /Applications/Perch.app --stdout "$OUT/perch-out.log" --stderr "$W/err.log"; for i in $(seq 1 40); do alive && break; sleep 0.25; done
  alive || { fail "Perch did not start"; return 1; }; waitev "$t" 20 " notch ."; sleep 3
  echo "Perch runs, pid $(pid), answers after $(calc "$(since "$t" | grep ' notch .' | head -1 | cut -d' ' -f1)-$t") s, the test's part is in it: $([ -f "/tmp/gap-$(pid)" ] && echo yes || echo NO)"
}
# text : TextEdit is in front and its text has the keyboard
text() { local i; for i in 1 2 3 4; do [ "$(front)" = TextEdit ] && return 0; [ "$(front)" = Perch ] && closewin; open -a TextEdit "$W/page.txt"; sleep 0.7; puppet click 300 400; sleep 0.4; done; [ "$(front)" = TextEdit ]; }
# until the bubble is gone and the microphone is off
quiet() { local i; for i in $(seq 1 120); do [ "$(bubble)" = none ] && [ "$(live)" = off ] && { sleep 0.3; return 0; }; sleep 0.1; done; return 1; }
# take KEY SECONDS HOW WORD : holds the key that long; the sentence ends just before the let-go. WORD - means nothing is said.
# DOWN, UP (the moments), LATE (that it listens no more, after UP), MICON, MICOFF (the microphone, from DOWN and from UP), NEW (let-gos that Perch noticed by itself), SAID (sentences that were written into TextEdit)
take() {
  local key="$1" secs="$2" how="${3:--}" word="${4:--}" k u0 s0 lead end
  u0=$(unseen); s0=$(sentences); BEFORE="$(bubble)/$(live)"; TK=$(now); touch "$W/held"
  mic hold "$key" "$W/held" "$how" "$(pid)" > "$W/held.txt" & k=$!
  if [ "$word" != - ]; then lead=$(calc "max($secs-2.3,0.6)"); sleep "$lead"; afplay "$W/$word.aiff"; sleep 0.25; else sleep "$secs"; fi
  [ -n "${SHOT:-}" ] && shot "$SHOT"; rm -f "$W/held"; wait $k
  DOWN=$(piece down); UP=$(last up); OFF=$(last off)
  waitev "${UP:-$TK}" "${WAIT:-22}" " pill .*(Done|Copied|none)"; sleep 0.7
  LISTENED=$(awk -v t="${DOWN:-0}" -v u="${UP:-0}" '$1>=t && $1<=u && $2=="pill" && /Listening/ {n=1} END {print n+0}' "$EV")
  end=$(awk -v t="${DOWN:-0}" '$1>=t && $2=="pill" { if (/Listening/) on=1; else if (on) { print $1; exit } }' "$EV"); LATE=""; [ -n "$end" ] && LATE=$(calc "$end-$UP")
  ON=$(onat "${DOWN:-0}")
  if [ -z "$ON" ] && [ "$LISTENED" = 1 ] && [ $KIND = microphone ] && KIND=device && [ -n "$(onat "${DOWN:-0}")" ]; then ON=$(onat "${DOWN:-0}"); echo "  macOS does not say it of Perch alone, the device itself is asked"; else KIND=${KIND0:-microphone}; fi; KIND0=$KIND
  GOES=$(offat "$ON"); MICON=""; [ -n "$ON" ] && MICON=$(calc "$ON-$DOWN"); MICOFF=""; [ -n "$GOES" ] && MICOFF=$(calc "$GOES-$UP")
  # So short a hold that the words of the bubble may not be read in time: the microphone itself tells.
  if [ "$secs" = 0.5 ] && [ "$LISTENED" = 0 ] && [ -n "$ON" ]; then LISTENED=1; end=$GOES; LATE=$MICOFF; fi
  END=$end; NEW=$(( $(unseen) - u0 )); SAID=$(( $(sentences) - s0 )); quiet
  WHY="$(calc "$UP-$DOWN") s down; microphone on ${MICON:-NEVER} s after the press, off ${MICOFF:-NEVER} s after the let-go; stopped listening ${LATE:-NEVER} s after it, noticed by itself $NEW, sentences $SAID$([ "$word" != - ] && echo ", $word"), before $BEFORE, $(since "$TK" | grep " pill " | cut -d' ' -f3- | tr '\n' ';' | cut -c1-200)"
}
over() { [ -n "$END" ] && [ "$(live)" = off ] && return 0; puppet key esc; sleep 0.6; echo "  still open, now ended with Esc: microphone $(live)"; }
idle() { is "$BEFORE" none/off; }
hid() { yes_ grep -qE '^gap closed [1-9][0-9]* kept 0 told, silent' "$W/held.txt"; }
# held NAME KEY SECONDS : a hold as always. It lasts until the let-go, Perch is shown the let-go itself, the words are there once and the microphone is off
held() {
  local ready want=1 w=-; [ "$3" = 0.5 ] && want=0 || { next; w=$WORD; }
  text && ready=1 || ready=0; take "$2" "$3" - "$w"
  # The bubble is read by another program and may be read late; the microphone is what counts when the two differ.
  local ends; ends=$(within "${LATE:-99}" -0.03 0.7); [ $ends = 1 ] || { [ -n "$LATE" ] && [ "$(within "${MICOFF:-99}" -0.03 0.7)" = 1 ] && [ "$(within "$LATE" -0.03 2.5)" = 1 ] && { ends=1; echo "  (the bubble was read late: $LATE s)"; }; }
  judge "$1, held $3 s" "$(both "$ready" "$(idle)")" "$(both "$LISTENED" "$(some "$OFF")" "$(some "$ON")")" "$(both "$ends" "$(within "${MICOFF:-99}" -0.03 0.7)" "$(is $NEW 0)" "$(is "$SAID" $want)" "$(is "$(live)" off)")" "$WHY"; over
}
# lost NAME KEY SECONDS : Perch is not shown the let-go. The take ends within about a second all the same, and the words are there once
lost() {
  local ready; next; text && ready=1 || ready=0; WAIT=16; take "$2" "$3" gone "$WORD"; unset WAIT
  judge "$1, a let-go that Perch is not shown" "$(both "$ready" "$(idle)")" "$(both "$LISTENED" "$(some "$OFF")" "$(some "$ON")" "$(hid)")" "$(both "$(within "${LATE:-99}" 0 1.2)" "$(within "${MICOFF:-99}" 0 1.2)" "$(is $NEW 1)" "$(is "$SAID" 1)" "$(is "$(live)" off)")" "$(grep '^gap' "$W/held.txt" | tr '\n' ' ')$WHY"; over
}
group() { section "dictation by $1"; quit; keep; defaults write $D dictation.key "$1"; text; begin; pkill -x KeyboardSetupAssistant; text; echo "  in front: $(front)"; }
usual() { held "Dictation $1, the first words after the start" $1 3; held "Dictation $1" $1 0.5; SHOT=dictation-$1 held "Dictation $1" $1 20; SHOT=""; lost "Dictation $1" $1 3; held "Dictation $1 after it" $1 3; }

echo > "$W/page.txt"; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; open -a TextEdit "$W/page.txt"
mic watch "$EV" & WATCH=$!; mic live "$LV" & LIVE=$!; sleep 1; echo "microphone before Perch: $(live)"
group rightCommand; usual rightCommand

section "words over a web page"
mkdir -p "$HOME/web"; top_='<!doctype html><meta charset=utf-8><title>'; css='<style>body{margin:0;font-size:30px}</style>'
echo "${top_}Reading</title>$css<p>A page to read.</p><p><a href='#x'>A link</a></p><script>onkeydown=e=>fetch('/v?key='+encodeURIComponent(e.key))</script>" > "$HOME/web/n.html"
echo "${top_}Form</title><style>body{margin:0}#a{width:900px;height:90px;font-size:28px;display:block}</style><form action='/v'><input id=a aria-label='fieldone'><p>Total \$20.00</p><button>Pay now</button></form><script>a.oninput=()=>fetch('/v?a='+encodeURIComponent(a.value))</script>" > "$HOME/web/f.html"
( cd "$HOME/web" && exec python3 -m http.server 8124 >> "$OUT/web.txt" 2>&1 ) & WEB=$!
page() { : > "$OUT/web.txt"; open -a Safari "http://127.0.0.1:8124/$1"; local i; for i in $(seq 1 20); do sleep 1; grep -q "GET /$1" "$OUT/web.txt" && break; done; sleep "${2:-2.5}"; hand frame Safari 100 60 1200 850 | cut -c1-120; }
cold() { osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; sleep 1.5; pkill -x Safari; sleep 0.8; page "$1" 4; puppet click 700 600; sleep 0.8; }
# got NAME : the lines of the page about it, in the order they came, from line L0 on. The keys that are only held do not count.
got() { tail -n "+$((L0+1))" "$OUT/web.txt" | grep "/v?$1=" | grep -vE 'key=(Meta|Shift|Control|Alt|Fn|CapsLock)[ &]' | sed -E 's/.*GET \/v\?([^ ]*) .*/\1/'; }
lines() { wc -l < "$OUT/web.txt" | tr -d ' '; }
# spoken NAME copied|written READY READ : the sentence is said while the key is held; READ prints where the words are to be. On the clipboard there is a mark before.
spoken() {
  local mark how="" clip val ok; next; mark="mark $RANDOM$RANDOM"; nt text "$mark"; sleep 0.6; take rightCommand 3 - "$WORD"; sleep 1; clip=$(pbpaste)
  since "$UP" | grep -q " pill .*Copied" && how=copied; since "$UP" | grep -q " pill .*Done" && how=written; val=$(eval "$4" | tail -1)
  if [ "$2" = copied ]; then ok=$(both "$(is "$how" copied)" "$(has "$clip" "$WORD")" "$(is "$(got key | wc -l | tr -d ' ')" 0)"); else ok=$(both "$(is "$how" written)" "$(has "$val" "$WORD")" "$(is "$clip" "$mark")"); fi
  judge "$1: $2" "$(both "$3" "$(idle)")" "$(both "$LISTENED" "$(some "$ON")" "$(some "$OFF")" "$(some "$how")")" "$ok" "${how:-nothing said}; clipboard “$(printf %s "$clip" | head -c 60)”, there “$(printf %s "$val" | tail -c 120)” | $WHY"; over
}
page n.html 6; cold n.html
# A key pressed by hand is noted by the page: so it has the keyboard, and letters typed into it would be seen.
L0=$(lines); puppet type "z"; sleep 0.7; R=$(both "$(is "$(front)" Safari)" "$(is "$(got key | head -1)" "key=z")"); L0=$(lines); spoken "a web page without a field" copied "$R" "got key"; shot words-page
L0=$(lines); lopen; R=$(both "$(yes_ eye shown)" "$(is "$(eye field)" "")" "$(is "$(front)" Safari)"); spoken "the launcher over a web page" written "$R" "eye field"; shot words-launcher; lclose; [ -z "$(got key)" ] || echo "  the page got letters: $(got key | tr '\n' ' ')"
page f.html 3; puppet click 400 190; sleep 0.6; L0=$(lines); puppet type "z"; sleep 0.7; R=$(both "$(is "$(front)" Safari)" "$(is "$(got a | tail -1)" "a=z")"); puppet key delete; sleep 0.4; L0=$(lines)
spoken "a field of a web page" written "$R" "got a | grep \"\$WORD\""; shot words-field
osascript -e 'tell application "Safari" to quit' >/dev/null 2>&1; sleep 1; pkill -x Safari; kill $WEB

room 150 "dictation by Control and Option" && { group controlOption; usual controlOption; }
quit; keep; kill $WATCH $LIVE; defaults write $D dictation.key rightCommand; echo "  let-gos that Perch noticed by itself: $(grep -c "let go unseen" "$OUT/perch-err.log")"
