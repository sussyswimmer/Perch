# the very first Maximize, and keys pressed while Perch starts
section "A1 the very first start on this Mac"
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true; tilekeys
# the very first start takes a while: Settings comes to the front at its end, wait for that so it does not come over WinA later
start; for i in $(seq 1 24); do [ "$(puppet front)" = Perch ] && break; sleep 0.4; done; echo "    in front after the start: $(puppet front)"; shut; wopen WinA "Alpha one:300,200,700,500"; hand raise WinA "Alpha one" >/dev/null
try "the first Maximize after the very first start"; P1=$(eye press 0 WinA "Alpha one" 5); echo "$P1" | sed 's/^/    /'; had "WinA was in front and its window where it began" has "$P1" 'in front WinA, window at 300 200 700 500'; saw "the window moved" has "$P1" 'moved after'
try "the second Maximize"; begin_() { hand set WinA "Alpha one" $HOME1 >/dev/null; hand raise WinA "Alpha one" >/dev/null; sleep 0.15; F0=$(w WinA); }; begin_; P1=$(eye press 0 WinA "Alpha one" 1.5); echo "$P1" | sed 's/^/    /'; had "WinA was in front and its window where it began" has "$P1" "in front WinA, window at $HOME1"; saw "the window moved" has "$P1" 'moved after'
shot first-start
# free : it fills the free room as macOS has it, the height left to the dock of Perch
free() { eq "$(w WinA)" "$(eye areas | head -1 | cut -d' ' -f1-3) $(w WinA | cut -d' ' -f4)"; }
section "A2 the same key again and again while Perch starts"
quit; try "Maximize pressed again and again from before the start"; begin_; had "the window is where it began" eq "$F0" "$HOME1"; had "WinA is in front" eq "$(puppet front)" WinA; had "Perch does not run" not alive
R=$(eye each WinA "Alpha one" 0 "$OUT/WinA-keys.log" 26); echo "$R" | sed 's/^/    /'; did "Perch began" has "$R" 'the program began'; saw "the key worked seven times" has "$R" 'moved=7 '; saw "no press was lost" has "$R" ' lost=0 '; shut
section "A3 one single press while Perch starts"
for D1 in 1.2 1.45; do quit
  try "one press of Maximize $D1 s after Perch began"; begin_; had "the window is where it began" eq "$F0" "$HOME1"; had "WinA is in front" eq "$(puppet front)" WinA; had "Perch does not run" not alive; L=$(wc -l < "$OUT/WinA-keys.log")
  R=$(eye early WinA "Alpha one" 0 $D1); echo "$R" | sed 's/^/    /'; PAST=$(tail -n +$((L+1)) "$OUT/WinA-keys.log" | grep -c 'KEY 0 '); echo "    presses that went past Perch to the app: $PAST"
  did "WinA was in front at the press" has "$R" "pressed .* in front WinA, window at $HOME1"; did "Perch had the key already" eq "$PAST" 0; did "Perch was not ready yet" has "$R" 'was ready [1-9][0-9]{2,} ms after the press, code 0'
  saw "it moved" has "$R" '^moved'; saw "the window went to its place all the same" free; saw "and Settings came to the front after that" has "$R" 'in front WinA then Perch'; shut
done
wopen WinB "Beta:700,420,640,420"
for D1 in 1.45 1.7; do quit; eye set WinB Beta 700 420 640 420 >/dev/null
  try "WinA comes to the front $D1 s after Perch began, then one press of Maximize"; begin_; hand raise WinB Beta >/dev/null; B0=$(fr WinB Beta); had "WinA is where it began" eq "$F0" "$HOME1"; had "WinB is in front, with a window" eq "$(puppet front) $B0" "WinB 700 420 640 420"; had "Perch does not run" not alive; L=$(wc -l < "$OUT/WinA-keys.log"); LB=$(wc -l < "$OUT/WinB-keys.log")
  R=$(eye risen WinA "Alpha one" 0 $D1); echo "$R" | sed 's/^/    /'; PAST=$(( $(tail -n +$((L+1)) "$OUT/WinA-keys.log" | grep -c 'KEY 0 ') + $(tail -n +$((LB+1)) "$OUT/WinB-keys.log" | grep -c 'KEY 0 ') )); echo "    presses that went past Perch: $PAST"
  did "WinB was in front when Perch began, WinA at the press" has "$R" "in front WinB, then WinB; .* in front WinA, window at $HOME1"; did "Perch had the key already" eq "$PAST" 0; did "Perch was not ready yet" has "$R" 'was ready [1-9][0-9]{2,} ms after the press, code 0'
  saw "it moved" has "$R" '^moved'; saw "WinA went to its place" free; saw "WinB stayed where it was" eq "$(fr WinB Beta)" "$B0"; saw "and Settings came to the front after that" has "$R" 'in front WinA then Perch'; [ $D1 = 1.45 ] && shot risen; shut
done
wquit WinB
