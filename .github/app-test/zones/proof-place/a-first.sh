# How soon after its start Perch takes the first key.
section "A1 the very first start on this Mac, step by step as in the run where Maximize did nothing"
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true; tilekeys; morekeys
eye watch 24 > "$OUT/watch-0.txt" 2>&1 &
( sample Perch 7 4 -wait -mayDie -file "$OUT/sample-0.txt" >/dev/null 2>&1 ) &
start; shut; wopen WinA "Alpha one:300,200,700,500"; hand raise WinA "Alpha one"
try "the first Maximize after the very first start"; P1=$(eye press 0 WinA "Alpha one" 5); echo "$P1" | sed 's/^/    /'; had "WinA was in front and its window where it began" has "$P1" 'in front WinA, window at 300 200 700 500'; saw "the window moved" has "$P1" 'moved after'
echo "    keys that went past Perch to the app: $(grep -c 'KEY 0 ' "$OUT/WinA-keys.log"); a key reaches Perch now: $(heard && echo yes)"
try "the second Maximize"; begin WinA; P1=$(eye press 0 WinA "Alpha one" 1.5); echo "$P1" | sed 's/^/    /'; had "WinA was in front and its window where it began" has "$P1" "in front WinA, window at $HOME1"; saw "the window moved" has "$P1" 'moved after'
shot first-start; cp "$OUT/WinA-keys.log" "$OUT/keys-0.log"; wait $(jobs -p) 2>/dev/null; head -40 "$OUT/watch-0.txt" | cut -c1-300 | sed 's/^/    /'
section "A2 more starts, with a window in front and the key pressed from the first moment"
for r in 1 2 3 4 5 6; do
  quit
  case $r in 1) H="again";; 2) H="nothing of it kept in memory"; sudo purge;; 3) H="its settings and files gone"; wipe; defaults write $D didFirstRun -bool true; tilekeys; morekeys;; 4) H="again, after that";;
  5) H="with two keys of the person's only"; python3 -c "import json,sys; p=sys.argv[1]; l=json.load(open(p)); json.dump([e for e in l if e['id'] in ('tmaximize','mark')], open(p,'w'))" "$SUP/shortcuts.json"; echo "    keys in the file: $(grep -o '"id"' "$SUP/shortcuts.json" | wc -l)";;
  6) H="again, and looked into"; tilekeys; morekeys; ( sample Perch 6 4 -wait -mayDie -file "$OUT/sample-6.txt" >/dev/null 2>&1 ) & ;; esac
  try "start $r, $H"; begin WinA; had "the window is where it began" eq "$F0" "$HOME1"; had "WinA is in front" eq "$(puppet front)" WinA; had "Perch does not run" not alive
  B=$(marks); L=$(wc -l < "$OUT/WinA-keys.log"); eye watch 9 > "$OUT/watch-$r.txt" 2>&1 & W=$!
  R=$(eye first WinA "Alpha one" 0 46 16); echo "$R" | tee "$OUT/first-$r.txt" | sed 's/^/    /'; wait $W 2>/dev/null
  did "Perch began" has "$R" 'the program began'; saw "the key works five times in a row" has "$R" 'inarow=5'; saw "from the first time on every press worked" has "$R" 'lostlater=0'
  echo "    presses that went past Perch to the app: $(tail -n +$((L+1)) "$OUT/WinA-keys.log" | grep -c 'KEY 0 '), the script key ran $(($(marks)-B)) times"; grep -vE '" layer (25|24|2147)' "$OUT/watch-$r.txt" | head -12 | cut -c1-260 | sed 's/^/    /'; shut
done
