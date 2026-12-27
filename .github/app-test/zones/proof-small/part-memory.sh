# What the pictures of Swoop cost, one part at a time. No verdict here, only numbers.
section "memory of the pictures"
mem() {
  room 110 "memory $1" || return; restart >/dev/null; closewin; sleep 1; puppet move 960 500; local n; n=$(wc -l < $M); tell perch.measure "memory $1"; waitm $((n+1)) " memory $1 PEAK" 90; sudo footprint "$(pid)" > "$OUT/foot-$1.txt" 2>&1; sudo vmmap -summary "$(pid)" > "$OUT/vmmap-$1.txt" 2>&1; waitm $((n+1)) " memory $1 END" 40
  tail -n +$((n+1)) $M | grep " memory $1 " | cut -d' ' -f4- | tr '\n' ';' | sed "s/^/  $1: /"; echo; head -30 "$OUT/foot-$1.txt" | grep -E "[0-9.]+ [KMG]B" | head -9 | cut -c1-110
}
for k in capture jpeg pool one windows loop; do mem $k; done
defaults write $D measure.answers -bool true; defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool false; mem real; shot swoop-real; defaults delete $D measure.answers
