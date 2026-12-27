# app: c9bca89a933e6ac63edbd3c3a6ddb440648d79b3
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
mkfifo /tmp/board; sudo sh -c "$PWD/bin/board run /tmp/board" > "$OUT/board.txt" 2>&1 & sleep 2.5; cat "$OUT/board.txt"; BOARD=$(grep -c "^ready 0" "$OUT/board.txt"); shot board

section "what macOS says of a key that is held"
mic signs; WAYS=hid,session,ownhid,ownsession,kernel; [ "$BOARD" = 1 ] && WAYS=board,$WAYS
guard 420 mic measure $WAYS | tee "$OUT/measure.txt"; COUNTED=$((COUNTED+$(grep -cE '^(PASS|FAIL)' "$OUT/measure.txt"))); FAILS=$((FAILS+$(grep -c '^FAIL' "$OUT/measure.txt")))
mic signs
[ "$BOARD" = 1 ] && grep -q "^PASS rightCommand by board" "$OUT/measure.txt" && WAY=board; echo "the keys are held by: $WAY"

section "the speech model"
wait $FETCH; tail -2 "$W/fetch.txt"; mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/" || fail "no speech model, what follows says nothing"
echo > "$W/page.txt"; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; open -a TextEdit "$W/page.txt"; mic watch "$EV" & WATCH=$!; sleep 1

group rightCommand controlOption
echo "  Perch may: $(sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "select service from access where client='dev.perch.Perch' and auth_value=2" | tr '\n' ' ')"
next; WAIT=60 take rightCommand 3 - "$WORD"; echo "  warming up: $WHY"
usual rightCommand
SHOT=listening held "with Shift for a moment, rightCommand" rightCommand 3 shifted
secret() { sleep 1.5; mic secure 1.5; }; DURING=secret; held "a password field in between, rightCommand" rightCommand 6; DURING=:
wander() { local i; for i in 1 2 3 4 5 6 7 8; do sleep 0.3; puppet move $((600+i*40)) 700 4; done; }; DURING=wander; held "the pointer moves, rightCommand" rightCommand 4; DURING=:
hands "then Return" - "puppet key return" 0; hands "then another tap" - again 0; hands "its let-go goes by unseen, then Return" eaten "puppet key return" 1
WAS=$WAY; WAY=hid; held "posted at the keyboards, rightCommand" rightCommand 3; lost "posted at the keyboards, rightCommand" rightCommand 3 past; WAY=session; held "posted in the session, rightCommand" rightCommand 3; lost "posted in the session, rightCommand" rightCommand 3 eaten; WAY=$WAS
asleep; dozes; held "after all that, rightCommand" rightCommand 3
swoopkey controlOption
room 130 "Globe" && { group function rightControl; usual function; swoopkey rightControl; }
room 130 "Option" && { quit; for s in ListenEvent PostEvent; do tccutil reset $s dev.perch.Perch; done; group rightOption hyper; echo "  with Accessibility alone"; usual rightOption; swoopkey hyper; }
room 130 "Control and Option" && { group controlOption function; usual controlOption; swoopkey function; }
room 90 "Control" && { group rightControl rightCommand; usual rightControl; room 60 "Swoop" && swoopkey rightCommand; }
section "end"; kill $WATCH; sudo pkill -x board; echo "let-gos that Perch noticed by itself: $(unseen)"; quit; crashes; grep -v "let go unseen" "$OUT/perch-err.log" | tail -5; tally 60
