# Letters typed fast into the launcher. First while no icon was ever drawn on this Mac; then with every processor of the Mac busy, by the hand of the older runs, which ends with its last letter, and by one that stays, in turn.
keep() { cat "$OUT/perch-err.log" >> "$OUT/err-keys.log" 2>/dev/null; rm -f "$OUT/perch-err.log"; }
section "letters typed fast into the launcher"
quit || force; for k in dictation.enabled launcher.enabled launcher.guideShown clips.enabled; do defaults write $D $k -bool true; done
start; closewin; asked "when Perch had opened"; F="$OUT/words.txt"; : > "$F"; t=$SECONDS; sleep 10
# With the repair the hand that stays, 5 ms a letter, as in the runs before it. Without it the hand of the older runs first: did it lose letters because the icons were new?
if grep -q "drawIcons" src/Sources/Perch/Launcher.swift; then lt words launcher alive 5 now 25 0 "$F"; lt words launcher alive 5 later 25 25 "$F"; lt words launcher puppet 24 now 25 50 "$F"
else lt words launcher puppet 24 now 25 0 "$F"; lt words launcher gone 5 now 25 25 "$F"; lt words launcher alive 5 now 25 50 "$F"; fi
echo "75 words, icons new to this Mac: $((SECONDS-t)) s"; shot launcher-after
B="$OUT/words-busy.txt"; : > "$B"; Y=""; for i in $(seq 1 $(( $(sysctl -n hw.ncpu) * 2 ))); do yes > /dev/null & Y="$Y $!"; done; sleep 1; echo "load: $(sysctl -n vm.loadavg), $(sysctl -n hw.ncpu) processors"
for b in 0 1 2 3; do room 760 "more words with the Mac busy" || break; lt words launcher puppet 24 now 11 $((b * 22)) "$B"; lt words launcher alive 24 now 11 $((b * 22 + 11)) "$B"; done; echo "load: $(sysctl -n vm.loadavg)"; kill $Y; wait $Y 2>/dev/null
echo "words done after $((SECONDS-t)) s"; quit || force; keep; python3 "$Z/keys.py" "$F" "$B" --log "$OUT/err-keys.log" | tee "$OUT/keys.txt" | cut -c1-900 | head -200
grep -h "icons" "$OUT/err-keys.log" | head -4; echo "the pictures of icons:"; icons
