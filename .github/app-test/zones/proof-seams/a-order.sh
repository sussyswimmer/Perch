# Which feature sees a key first, whatever was switched off and on again
section "a normal start"
alpha; beta; restart; shut; sleep 1; raise WinB; raise WinA; echo "    taps $(seam taps)"; T_START=$(now)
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
