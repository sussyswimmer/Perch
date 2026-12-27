# How soon after its start Perch takes the first key.
section "A1 the very first start on this Mac, step by step as in the run where Maximize did nothing"
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true; tilekeys; morekeys
eye watch 24 > "$OUT/watch-0.txt" 2>&1 &
start; shut; wopen WinA "Alpha one:300,200,700,500"; echo "    WinA began at $(head -1 "$OUT/WinA-keys.log" | cut -d" " -f1)"; hand raise WinA "Alpha one"
try "the first Maximize after the very first start"; P1=$(eye press 0 WinA "Alpha one" 5); echo "$P1" | sed 's/^/    /'; had "WinA was in front and its window where it began" has "$P1" 'in front WinA, window at 300 200 700 500'; saw "the window moved" has "$P1" 'moved after'
echo "    keys that went past Perch to the app: $(grep -c 'KEY 0 ' "$OUT/WinA-keys.log"); a key reaches Perch now: $(heard && echo yes)"
try "the second Maximize"; begin WinA; P1=$(eye press 0 WinA "Alpha one" 1.5); echo "$P1" | sed 's/^/    /'; had "WinA was in front and its window where it began" has "$P1" "in front WinA, window at $HOME1"; saw "the window moved" has "$P1" 'moved after'
shot first-start; cp "$OUT/WinA-keys.log" "$OUT/keys-0.log"; wait $(jobs -p) 2>/dev/null; head -40 "$OUT/watch-0.txt" | cut -c1-300 | sed 's/^/    /'
section "A2 more starts: each press moves the window, however late, or the app gets the key because Perch is not there yet"
for r in 1 2; do
  quit
  case $r in 1) H="again";; 2) H="nothing of it kept in memory"; sudo purge;; esac
  try "start $r, $H"; begin WinA; had "the window is where it began" eq "$F0" "$HOME1"; had "WinA is in front" eq "$(puppet front)" WinA; had "Perch does not run" not alive
  R=$(eye each WinA "Alpha one" 0 "$OUT/WinA-keys.log" 26); echo "$R" | tee "$OUT/each-$r.txt" | sed 's/^/    /'
  did "Perch began" has "$R" 'the program began'; saw "the key worked seven times" has "$R" 'moved=7 '; saw "no press was lost" has "$R" ' lost=0 '; shut
done
section "A3 one single press while Perch is starting"
for D1 in 1.2 1.45 1.3; do quit
  try "one press of Maximize $D1 s after Perch began"; begin WinA; had "the window is where it began" eq "$F0" "$HOME1"; had "WinA is in front" eq "$(puppet front)" WinA; had "Perch does not run" not alive; L=$(wc -l < "$OUT/WinA-keys.log")
  R=$(eye early WinA "Alpha one" 0 $D1); echo "$R" | sed 's/^/    /'; PAST=$(tail -n +$((L+1)) "$OUT/WinA-keys.log" | grep -c 'KEY 0 '); echo "    presses that went past Perch to the app: $PAST"
  did "WinA was in front at the press" has "$R" "pressed .* in front WinA, window at $HOME1"; did "Perch had the key already" eq "$PAST" 0; did "Perch was not ready yet" has "$R" 'was ready [1-9][0-9]{2,} ms after the press, code 0'
  saw "the window went to its place all the same" eq "$(w WinA)" "$(eye areas | head -1 | cut -d' ' -f1-3) $(w WinA | cut -d' ' -f4)"; saw "it moved" has "$R" '^moved'; saw "and Settings came to the front after that" has "$R" 'in front WinA then Perch'; shut
done
section "A3b another window comes to the front while Perch is starting: the key is for that one"
wopen WinB "Beta:700,420,640,420"
for D1 in 1.2 1.45 1.7; do quit; eye set WinB Beta 700 420 640 420 >/dev/null
  try "WinA comes to the front $D1 s after Perch began, then one press of Maximize"; begin WinA; hand raise WinB Beta; B0=$(fr WinB Beta); had "WinA is where it began" eq "$F0" "$HOME1"; had "WinB is in front, with a window" eq "$(puppet front) $B0" "WinB 700 420 640 420"; had "Perch does not run" not alive; L=$(wc -l < "$OUT/WinA-keys.log"); LB=$(wc -l < "$OUT/WinB-keys.log")
  R=$(eye risen WinA "Alpha one" 0 $D1); echo "$R" | sed 's/^/    /'; PAST=$(( $(tail -n +$((L+1)) "$OUT/WinA-keys.log" | grep -c 'KEY 0 ') + $(tail -n +$((LB+1)) "$OUT/WinB-keys.log" | grep -c 'KEY 0 ') )); echo "    presses that went past Perch: $PAST"
  did "WinB was in front when Perch began, WinA at the press" has "$R" "in front WinB, then WinB; .* in front WinA, window at $HOME1"; did "Perch had the key already" eq "$PAST" 0; did "Perch was not ready yet" has "$R" 'was ready [1-9][0-9]{2,} ms after the press, code 0'
  saw "WinA went to its place" eq "$(w WinA)" "$(eye areas | head -1 | cut -d' ' -f1-3) $(w WinA | cut -d' ' -f4)"; saw "it moved" has "$R" '^moved'; saw "WinB stayed where it was" eq "$(fr WinB Beta)" "$B0"; saw "and Settings came to the front after that" has "$R" 'in front WinA then Perch'; [ $D1 = 1.2 ] && shot risen; shut
done
wquit WinB
section "A4 with Settings in front for a while the same key leaves the windows alone, as before"
restart; try "Maximize with Settings in front"; begin WinA; had "the window is where it began" eq "$F0" "$HOME1"; open -a /Applications/Perch.app; sleep 2.5; had "Settings is in front" eq "$(puppet front)" Perch; rm -f "$OUT/fired.txt"; do_ maximize 1.2; did "the keys reach Perch" heard; did "Settings is still in front" eq "$(puppet front)" Perch; saw "the window did not move" eq "$(w WinA)" "$HOME1"
hand raise WinA "Alpha one"; do_ maximize 1.2; saw "with WinA in front again it does" not eq "$(w WinA)" "$HOME1"
restart; shut
