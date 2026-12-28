# Letters typed fast into the launcher: 25 words for each of six ways with a hand that stays, then the hand of the older runs, which ends with its last letter, then TextEdit without Perch.
keep() { cat "$OUT/perch-err.log" >> "$OUT/err-keys.log" 2>/dev/null; rm -f "$OUT/perch-err.log"; }
section "letters typed fast into the launcher"
quit || force; for k in dictation.enabled launcher.enabled launcher.guideShown clips.enabled; do defaults write $D $k -bool true; done
start; closewin; asked "when Perch had opened"; F="$OUT/words.txt"; : > "$F"; t=$SECONDS; o=0
for g in 5 15 30; do for w in now later; do lt words launcher alive $g $w 25 $o "$F"; o=$((o + 25)); done; done; echo "150 words by a hand that stays: $((SECONDS-t)) s"
lt words launcher puppet 24 now 60 0 "$F"; lt words launcher puppet 24 later 10 60 "$F"; lt words launcher gone 24 now 20 70 "$F"; echo "90 words by a hand that ends: $((SECONDS-t)) s"
G="$OUT/words-fresh.txt"; : > "$G"
for i in 1 2 3 4 5; do room 300 "opening Perch anew" || break; quit || force; keep; start; closewin; if [ $((i % 2)) = 0 ]; then lt words launcher puppet 24 now 3 $((i * 7)) "$G"; lt words launcher alive 24 now 3 $((i * 7 + 3)) "$G"; else lt words launcher alive 24 now 3 $((i * 7)) "$G"; lt words launcher puppet 24 now 3 $((i * 7 + 3)) "$G"; fi; done
quit || force; keep; : > "$W/page.txt"; open -a TextEdit "$W/page.txt"; sleep 2; echo "in front, without Perch: $(puppet front)"; lt words textedit puppet 24 now 40 0 "$F"; lt words textedit alive 5 now 20 40 "$F"; pkill -x TextEdit
echo "words done after $((SECONDS-t)) s"; python3 "$Z/keys.py" "$F" "$G" --log "$OUT/err-keys.log" | tee "$OUT/keys.txt" | cut -c1-900 | head -230
