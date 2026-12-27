# What the pictures of Swoop cost with every way to ask the service. No verdict here, only numbers.
section "memory while Swoop works"
( exec python3 "$Z/ai.py" > "$OUT/ai-err.txt" 2>&1 ) & AI=$!
mem() { # WAY
  room 130 "memory $1" || return; defaults write $D measure.way "$1"; : > "$OUT/asked.txt"; restart >/dev/null; closewin; sleep 1; puppet move 960 500; local n; n=$(wc -l < $M); tell perch.measure "memory real"; waitm $((n+1)) " memory real PEAK" 130
  sudo footprint "$(pid)" > "$OUT/foot-$1.txt" 2>&1; sudo vmmap -summary "$(pid)" > "$OUT/vmmap-$1.txt" 2>&1; sudo heap -s "$(pid)" 2>&1 | head -60 > "$OUT/heap-$1.txt"; waitm $((n+1)) " memory real END" 40
  tail -n +$((n+1)) $M | grep " memory real " | cut -d' ' -f4- | tr '\n' ';' | sed "s/^/  $1: /"; echo; echo "  sent: $(tail -1 "$OUT/asked.txt")"; grep -E "[0-9.]+ [KMG]B" "$OUT/foot-$1.txt" | head -5 | cut -c1-110
}
defaults write $D measure.answers -bool true; defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool false; quit
for k in shared own each upload none; do mem $k; done; shot swoop-real; kill $AI 2>/dev/null; defaults delete $D measure.answers; defaults delete $D measure.way
