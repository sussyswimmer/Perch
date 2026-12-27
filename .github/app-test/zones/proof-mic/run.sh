# app: 208387d2714741409722cc8761b7931496035a43
# os: macos-15 macos-26
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-mic"; LIMIT=1440; source "$Z/common.sh"; source "$Z/part-keys.sh"
# Temporary: what macOS says of a held key, and whether Dictation and Swoop end with it.
section "ready, macOS $OSV"
quit; defaults write com.apple.HIToolbox AppleFnUsageType -int 0; defaults write $D dictation.enabled -bool true; defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool true
loopback
SAY="elephant piano garden coffee mountain bicycle camera umbrella jacket guitar rocket candle sugar island parrot hammer basil dolphin kitchen winter orange pencil window tiger helmet ticket blanket carpet engine basket button rabbit lantern pumpkin saddle trumpet violin"
for w in $SAY; do say -o "$W/$w.aiff" "Please bring the $w tomorrow."; done; echo "sentences: $(ls "$W"/*.aiff | wc -l)"
( guard 400 "$P" --speech-fetch "$HOME/speech" > "$W/fetch.txt" 2>&1 ) & FETCH=$!
# A keyboard that exists only in this Mac. macOS wants it signed as one that may be made; tried with and without.
codesign --force --sign - --entitlements "$Z/board.entitlements" bin/board 2>&1 | tail -1; csrutil status; mkfifo /tmp/board
for try in signed plain; do
  sudo sh -c "$PWD/bin/board run /tmp/board" > "$OUT/board-$try.txt" 2>&1 & sleep 3; echo "keyboard, $try: $(tr '\n' ' ' < "$OUT/board-$try.txt")"
  BOARD=$(grep -c "^ready 0" "$OUT/board-$try.txt"); [ "$BOARD" = 1 ] && break; codesign --remove-signature bin/board; codesign --force --sign - bin/board 2>/dev/null
done; hidutil list 2>/dev/null | grep -i "test keyboard" | head -3; shot board

section "what macOS says of a key that is held"
mic signs; WAYS=hid,session; [ "$BOARD" = 1 ] && WAYS=board,$WAYS
guard 420 mic measure $WAYS | tee "$OUT/measure.txt"; COUNTED=$((COUNTED+$(grep -cE '^(PASS|FAIL)' "$OUT/measure.txt"))); FAILS=$((FAILS+$(grep -c '^FAIL' "$OUT/measure.txt")))
mic signs
[ "$(grep -cE '^PASS [a-zA-Z]+ by board, nothing else' "$OUT/measure.txt")" = 6 ] && WAY=board; echo "the keys are held by: $WAY"

section "the speech model"
wait $FETCH; tail -2 "$W/fetch.txt"; mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/" || fail "no speech model, what follows says nothing"
echo > "$W/page.txt"; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; open -a TextEdit "$W/page.txt"; mic watch "$EV" & WATCH=$!; sleep 1

group rightCommand controlOption
next; WAIT=60 take rightCommand 3 - "$WORD"; echo "  warming up: $WHY"
usual rightCommand
lost "Dictation rightCommand" rightCommand 3 told; lost "Dictation rightCommand" rightCommand 3 password; SHOT=listening held "Perch's taps are off for a moment while the key stays down, rightCommand" rightCommand 5 doze
held "with Shift for a moment, rightCommand" rightCommand 3 shifted
secret() { sleep 1.5; mic secure 1.5; }; DURING=secret; held "a password field in between, rightCommand" rightCommand 6; DURING=:
wander() { local i; for i in 1 2 3 4 5 6 7 8; do sleep 0.3; puppet move $((600+i*40)) 700 4; done; }; DURING=wander; held "the pointer moves, rightCommand" rightCommand 4; DURING=:
hands "then Return" - "puppet key return" 0; hands "then another tap" - again 0; hands "its let-go goes by unseen, then Return" gone "puppet key return" 1
WAS=$WAY; for WAY in hid session; do [ $WAY = $WAS ] || { held "posted by $WAY, rightCommand" rightCommand 3; lost "posted by $WAY, rightCommand" rightCommand 3 gone; }; done; WAY=$WAS
swoopkey controlOption; speak controlOption controlOption 3 told
room 130 "Globe" && { group function rightControl; usual function; swoopkey rightControl; }
room 130 "Option" && { quit; for s in ListenEvent PostEvent; do tccutil reset $s dev.perch.Perch; done | sort -u; group rightOption hyper; echo "  with Accessibility alone"; usual rightOption; swoopkey hyper; }
room 130 "Control and Option" && { group controlOption function; usual controlOption; swoopkey function; }
room 130 "Control" && { group rightControl rightCommand; usual rightControl; room 60 "Swoop" && swoopkey rightCommand; }
section "end"; kill $WATCH; sudo pkill -x board; echo "let-gos that Perch noticed by itself: $(unseen)"; quit; crashes; grep -v "let go unseen" "$OUT/perch-err.log" | tail -5; tally 100
