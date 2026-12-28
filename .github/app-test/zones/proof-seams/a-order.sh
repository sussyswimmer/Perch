# Which feature sees a key first, whatever was switched off and on again
raise() { hand raise "$1" "$(title "$1")" >/dev/null; sleep 0.25; }
lines_() { local n; n=$(grep -c "KEY $2 " "$OUT/$1-keys.log" 2>/dev/null); echo "${n:-0}"; }
still() { echo "$(w WinA) | $(w WinB)"; }
words_() { echo "$(texts WinA) | $(texts WinB)"; }
off_() { echo "microphone $(live), Perch says: $(bubble)"; [ "$(live)" = off ]; }
# the microphone went on at ON (or never) and off again before UP
before_up() { local on off; on=$(micon "$T1"); off=$(micoff "$on"); echo "on $([ -n "$on" ] && calc "$on-$T1" || echo not at all), off $([ -n "$off" ] && calc "$off-$UP" || echo NEVER) s from the let-go; $(said "$T1")"; [ -z "$on" ] || { [ -n "$off" ] && [ "$(python3 -c "print(1 if $off<=$UP-0.2 else 0)")" = 1 ]; }; }
report() { local on off; on=$(micon "$T1"); off=$(micoff "$on"); echo "    microphone on $([ -n "$on" ] && calc "$on-$T1" || echo -) s after the press, off $([ -n "$off" ] && calc "$off-$UP" || echo NEVER) s after the let-go, now $(live); $(said "$T1")"; }
idle() { echo "$(front), microphone $(live), $(bubble)"; [ "$(front)" = "$1" ] && [ "$(live)" = off ] && [ "$(bubble)" = none ]; }
# speak SECONDS : a sentence after that long, while the script goes on
speak() { next; ( sleep "$1"; afplay "$W/$WORD.aiff" ) > /dev/null 2>&1 & SP=$!; }
tab_() { # tab_ STATE [talk]
  local a b; try "$1: right Command and Tab, $([ -n "$2" ] && echo "held while somebody speaks" || echo briefly)"; begin WinA "$HOME1"; sleep 0.15; a="$(still)"; b="$(words_)"; had "WinA is in front and nothing listens" idle WinA; T1=$(now)
  if [ -n "$2" ]; then speak 0.4; RCMD=1 hand cmdtab tab sleep:2 > "$W/tab.txt"; wait $SP; else RCMD=1 hand cmdtab quick tab > "$W/tab.txt"; fi
  UP=$(sed -nE 's/^let go ([0-9.]+).*/\1/p' "$W/tab.txt"); UP=${UP:-$(now)}; report; did "the switcher brought WinB to the front" eq "$(front)" WinB
  saw "the microphone is off" off_; [ -n "$2" ] && { saw "it was off before the key came up" before_up; sleep 2; }; saw "nothing was typed" eq "$(words_)" "$b"; saw "no window moved" eq "$(still)" "$a"; calm; }
q_() { # q_ STATE [SECONDS that Command is down before Q [and after it]]
  local a b n; try "$1: right Command and Q, briefly${2:+, Command $2 s before}${3:+ and $3 s after}"; begin WinA "$HOME1"; sleep 0.15; a="$(still)"; b="$(words_)"; n=$(lines_ WinA 12); had "WinA is in front and nothing listens" idle WinA; T1=$(now)
  seam seq +54 w${2:-0.05} t12 w${3:-0.03} -54 > "$W/seq.txt"; UP=$(awk '$1=="up" && $2==54 {print $3}' "$W/seq.txt"); sleep 1.3; report; did "Perch kept the Q, or WinA would have quit" runs WinA; did "WinA got no Q" eq "$(lines_ WinA 12)" "$n"
  saw "the microphone is off" off_; saw "nothing was typed" eq "$(words_)" "$b"; saw "no window moved" eq "$(still)" "$a"; calm; }
ql_() { # ql_ STATE [talk]
  local b; try "$1: right Command and Q, held${2:+ while somebody speaks}"; hand set WinA "Alpha one" $HOME1 >/dev/null; wopen WinQ "Quits:500,400,500,300"; b="$(words_)"; had "WinQ is in front and nothing listens" idle WinQ; T1=$(now); [ -n "$2" ] && speak 0.3
  seam seq +54 w0.06 r12:2.2 w0.1 -54 > "$W/seq.txt"; UP=$(awk '$1=="up" && $2==54 {print $3}' "$W/seq.txt"); sleep 0.9; [ -n "$2" ] && { wait $SP; sleep 2; }; report; did "WinQ has quit" not runs WinQ
  saw "the microphone is off" off_; saw "it was off before the key came up" before_up; saw "nothing was typed" eq "$(words_)" "$b"; wquit WinQ; calm; }
got_left() { echo "[$LEFTKEY] window $(w WinA)"; [ -n "$LEFTKEY" ] || [ "$(w WinA)" != "$HOME1" ]; }
all_four() { echo "$LEFTKEY"; python3 -c "import re,sys; m=re.search(r'flags ([0-9a-f]+)',sys.argv[1]); raise SystemExit(0 if m and int(m[1],16)&0x1E0000==0x1E0000 else 1)" "$LEFTKEY"; }
left_() { # left_ STATE
  local n; try "$1: one key for the four on right Option, with the left arrow"; begin WinA "$HOME1"; sleep 0.15; had "WinA is in front and nothing listens" idle WinA; had "it is where it began" eq "$F0" "$HOME1"; n=$(wc -l < "$OUT/WinA-keys.log")
  seam seq +61 w0.35 t123 w0.1 -61 > "$W/seq.txt"; sleep 1; LEFTKEY=$(tail -n "+$((n+1))" "$OUT/WinA-keys.log" | grep "KEY 123 " | tail -1); did "the arrow arrived, or the window moved" got_left
  saw "WinA got it with all four" all_four; saw "the window stands" eq "$(w WinA)" "$HOME1"; saw "the microphone is off" off_; }
soon_off() { local on off; on=$(micon "$T1"); off=$(micoff "$on"); echo "off $([ -n "$off" ] && calc "$off-$UP" || echo NEVER) s after the let-go"; [ -n "$off" ] && [ "$(python3 -c "print(1 if -0.05<=$off-$UP<=$1 else 0)")" = 1 ]; }
once() { local n; n=$(texts WinA | grep -o "bring the $WORD" | wc -l | tr -d ' '); echo "$n times"; [ "$n" = 1 ]; }
done_() { local i; for i in $(seq 1 120); do awk -v t="$UP" '$1>=t+0' "$EV" | grep -qE " pill (Done|Copied|none)" && break; sleep 0.1; done; sleep 0.8; }
hold_() { # hold_ STATE
  try "$1: right Command alone, held while a sentence is said"; raise WinA; had "WinA is in front and nothing listens" idle WinA; T1=$(now); speak 0.7; seam seq +54 w3.4 -54 > "$W/seq.txt"; UP=$(awk '$1=="up" && $2==54 {print $3}' "$W/seq.txt"); wait $SP; done_; report
  did "the microphone was on" test -n "$(micon "$T1")"; saw "it was on until the let-go" soon_off 0.7; saw "the sentence is there once, $WORD" once; saw "the microphone is off" off_; calm; }
# turn PANE TEXT : the switch of a feature off and on again
turn() { local a b c; pane_ "$1"; a=$(seam switch "$2"); [ "$a" = none ] && { puppet scroll 1100 600 -14 >/dev/null 2>&1; sleep 0.6; a=$(seam switch "$2"); }; seam switch "$2" press; sleep 0.8; b=$(seam switch "$2"); sleep 0.4; seam switch "$2" press; sleep 0.8; c=$(seam switch "$2"); TURN="$a $b $c"; sleep 0.7; echo "    “$2”: $TURN, taps $(seam taps)"; [ "$TURN" = "1 0 1" ] || shot "switch-$1"; }
turned() { [ "$TURN" = "1 0 1" ]; }
gone() { try "$1"; did "the switch went off and on again" turned || { calm; return 1; }; return 0; }
made() { awk -v t="$1" '$1+0>=t+0 {n+=$3} END {print n+0}' "$TW"; }

section "a normal start"
alpha; beta; restart; shut; raise WinA; echo "    taps $(seam taps)"; T_START=$(now)
S="after the start"; tab_ "$S"; q_ "$S"; q_ "$S" 0.6; ql_ "$S" talk; left_ "$S"; shot after-start; hold_ "$S"

section "the window switcher off and on again"
turn Windows "Show windows on ⌘ Tab"; S="after the switcher was switched off and on"; gone "$S" && { tab_ "$S"; tab_ "$S" talk; q_ "$S"; ql_ "$S"; left_ "$S"; hold_ "$S"; }
section "the window ring off and on again"
turn Windows "Move windows with the ring"; S="after the ring was switched off and on"; gone "$S" && { left_ "$S"; tab_ "$S"; q_ "$S"; }
section "Dictation off and on again"
turn Dictation "Dictation"; S="after Dictation was switched off and on"; gone "$S" && { tab_ "$S"; q_ "$S"; left_ "$S"; }
section "one key for the four, and Hold Command-Q, off and on again"
turn "Mouse & Keyboard" "One key for ⌃⌥⇧⌘"; turn "Mouse & Keyboard" "Hold ⌘Q to quit"; S="after both were switched off and on"; gone "$S" && { q_ "$S"; left_ "$S"; tab_ "$S"; }

section "a switch is moved while Dictation listens"
pane_ Windows; raise WinA
try "hands-free, and the switcher is switched off and on meanwhile"; had "WinA is in front and nothing listens" idle WinA; T1=$(now); seam seq +54 w0.12 -54 > "$W/seq.txt"; UP=$(awk '$1=="up" && $2==54 {print $3}' "$W/seq.txt"); sleep 1; had "the microphone is on, without the key" eq "$(live)" on
A=$(seam switch "Show windows on ⌘ Tab" times 2 0.5 | tr '\n' ' '); echo "    $A"; did "the switch was pressed twice" has "$A" 'answer 0 .*answer 0'; sleep 0.4; saw "it still listens" eq "$(live)" on; next; afplay "$W/$WORD.aiff"; sleep 0.3; UP=$(now); puppet key return; done_; report; saw "Return ends it" soon_off 0.8; saw "the sentence is there once, $WORD" once; calm
try "the key held, and the switcher is switched off and on meanwhile"; raise WinA; had "WinA is in front and nothing listens" idle WinA; T1=$(now); speak 2.6; seam seq +54 w5.6 -54 > "$W/seq.txt" & K=$!; sleep 0.7; A=$(seam switch "Show windows on ⌘ Tab" times 2 0.3 | tr '\n' ' '); T2=$(now); wait $K $SP; UP=$(awk '$1=="up" && $2==54 {print $3}' "$W/seq.txt"); echo "    $A, done $(calc "$UP-$T2") s before the let-go"
did "the switch was pressed twice while the key was down" least "$T2" "$UP"; did "the microphone was on" test -n "$(micon "$T1")"; done_; report; saw "it was on until the let-go" soon_off 1.2; saw "the sentence is there once, $WORD" once; calm
