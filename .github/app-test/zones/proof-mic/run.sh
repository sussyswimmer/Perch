# app: ce86cb25882f36f271327ad05d2cd9ff6a4431bc
# os: macos-15 macos-26
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-mic"; LIMIT=1440; source "$Z/common.sh"; source "$Z/part-keys.sh"
# Temporary: Dictation and Swoop end with the key, also when Perch is not shown the let-go. What macOS says of a held key was measured before (run 52161775299).
section "ready, macOS $OSV"
quit; defaults write com.apple.HIToolbox AppleFnUsageType -int 0; defaults write $D dictation.enabled -bool true; defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool true; caffeinate -dis & CAFF=$!
loopback
SAY="elephant piano garden coffee mountain bicycle camera umbrella jacket guitar rocket candle sugar island parrot hammer basil dolphin kitchen winter orange pencil window tiger helmet ticket blanket carpet engine basket button rabbit lantern pumpkin saddle trumpet violin"
for w in $SAY; do say -o "$W/$w.aiff" "Please bring the $w tomorrow."; done; echo "sentences: $(ls "$W"/*.aiff | wc -l)"
guard 400 "$P" --speech-fetch "$HOME/speech" > "$W/fetch.txt" 2>&1; tail -2 "$W/fetch.txt"; mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/" || fail "no speech model, what follows says nothing"
if [ "${OSV%%.*}" = 26 ]; then
  section "what macOS says of a key that is held"
  guard 330 mic measure hid,session | tee "$OUT/measure.txt"; COUNTED=$((COUNTED+$(grep -cE '^(PASS|FAIL)' "$OUT/measure.txt"))); FAILS=$((FAILS+$(grep -c '^FAIL' "$OUT/measure.txt"))); mic signs
fi
echo > "$W/page.txt"; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; open -a TextEdit "$W/page.txt"; mic watch "$EV" & WATCH=$!; sleep 1

group rightCommand controlOption
next; WAIT=60 take rightCommand 3 - "$WORD"; echo "  warming up: $WHY"; mic ends 10; sleep 1; quiet
usual rightCommand
SHOT=listening lost "Dictation rightCommand" rightCommand 20 gone; held "Perch is left out for a moment while the key stays down, rightCommand" rightCommand 5 doze
lost "Dictation rightCommand, macOS forgot the key before" rightCommand 4 wiped+gone; lost "Dictation rightCommand" rightCommand 3 password; held "with Shift for a moment, rightCommand" rightCommand 3 shifted
hands "then another tap" - again 0; hands "its let-go goes by unseen, then Return" gone "puppet key return" 1
WAY=session; held "posted in the session, rightCommand" rightCommand 3; lost "posted in the session, rightCommand" rightCommand 3 gone; WAY=hid
swoopkey controlOption; settings Swoop > /dev/null; sleep 0.8; speak controlOption controlOption 3 told; speak "controlOption, macOS forgot the key before" controlOption 4 wiped+gone; closewin
if [ "${OSV%%.*}" != 26 ]; then room 720 "ten minutes" && { section "ten minutes"; limit; }; fi
room 110 "Globe" && { group function rightControl; usual function; swoopkey rightControl; }
room 110 "Option" && { quit; for s in ListenEvent PostEvent; do tccutil reset $s dev.perch.Perch; done | sort -u; group rightOption hyper; echo "  with Accessibility alone"; usual rightOption; swoopkey hyper; }
room 110 "Control and Option" && { group controlOption function; usual controlOption; swoopkey function; }
room 110 "Control" && { group rightControl rightCommand; usual rightControl; swoopkey rightCommand; }
room 110 "Hyper" && { group hyper rightOption; usual hyper; swoopkey rightOption; }
section "end"; kill $WATCH $CAFF; echo "let-gos that Perch noticed by itself: $(unseen)"; quit; crashes; grep -v "let go unseen" "$OUT/perch-err.log" | tail -5; tally 25
# run 1798407633
