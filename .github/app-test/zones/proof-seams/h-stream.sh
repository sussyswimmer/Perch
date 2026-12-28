# How often the taps are made anew in ordinary use, and what becomes of keys pressed meanwhile
section "ordinary use"
alpha; beta; T2=$(now); C0=$(wc -l < "$TW")
for i in 1 2 3; do raise WinA; raise WinB; hand cmdtab quick tab >/dev/null; done; raise WinA; seam seq +54 w1.2 -54 >/dev/null; sleep 2; calm; for a in left right maximize restore; do do_ $a; done; open "$HOME/Documents"; sleep 1.5; puppet move 700 300; puppet move 960 14; sleep 1; puppet key esc; puppet move 700 640; sleep 0.6; pane_ Windows; shut; hand ring sleep:0.6 esc >/dev/null 2>&1; raise WinA; seam seq +54 w0.05 t12 -54 >/dev/null; sleep 1; calm
echo "    in $(calc "$(now)-$T2") s of ordinary use: $(made "$T2") taps made anew, $(( $(wc -l < "$TW") - C0 )) changes of the list"; awk -v t="$T2" '$1+0>=t+0' "$TW" | cut -c1-230 | head -8
section "keys pressed while the taps are made anew"
num() { sed -nE "s/.*$1 ([0-9]+).*/\1/p" "$W/$2.txt" | head -1; }
stream_() { # stream_ NAME WHAT : what happens meanwhile is run by the shell
  local t n; raise WinA; t=$(now); seam stream 13 8 > "$W/$1.txt" & K=$!; sleep 1.4; eval "$2"; wait $K; n=$(made "$t"); grep -E "^sent" "$W/$1.txt"; grep -E "^(lost|twice)" "$W/$1.txt" | head -12 | tr '\n' ' '; echo; echo "    taps made anew meanwhile: $n"; MADE=$n; [ "$1" != still ] && awk -v t="$t" '$1+0>=t+0 {print $1}' "$TW" | head -40 | tr '\n' ' ' | cut -c1-600; echo; }
stream_ still 'sleep 1'; try "a stream of keys, nothing moved"; had "keys were sent" least 300 "$(num sent still)"; saw "none is lost" eq "$(num lost still)" 0; saw "none comes twice" eq "$(num twice still)" 0
pane_ Windows; seam switch "Show windows on ⌘ Tab"
stream_ moved 'seam switch "Show windows on ⌘ Tab" times 14 0.35 | tail -1'; try "a stream of keys, a switch is moved 14 times"; had "keys were sent" least 300 "$(num sent moved)"; did "taps were made anew" least 14 "$MADE"; echo "    longest wait: $(sed -nE 's/.*longest ([0-9-]+) ms.*/\1/p' "$W/moved.txt") ms"; saw "none is lost" eq "$(num lost moved)" 0; saw "none comes twice" eq "$(num twice moved)" 0; saw "all in order" eq "$(sed -nE 's/.*out of order ([0-9]+) .*/\1/p' "$W/moved.txt")" 0
S="right after a switch was moved 14 times in seconds"; try "$S"; had "the switch is on" eq "$(seam switch "Show windows on ⌘ Tab")" 1; saw "all 4 taps are there" four; q_ "$S"; tab_ "$S"; hold_ "$S"; pane_ Windows
[ "$(seam switch "Show windows on ⌘ Tab")" = 1 ] || seam switch "Show windows on ⌘ Tab" press; shut
stream_ notice 'for i in 1 2 3; do flip notice; sleep 3; done'; try "a stream of keys, Accessibility changes for another app"; had "keys were sent" least 300 "$(num sent notice)"; did "taps were made anew" least 3 "$MADE"; saw "none is lost" eq "$(num lost notice)" 0; saw "none comes twice" eq "$(num twice notice)" 0
sleep 1.5; S="after three changes of Accessibility"; try "$S"; saw "all 4 taps are there" four; q_ "$S"
