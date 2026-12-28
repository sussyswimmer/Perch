# app: f7041d84198fd01a756325965a3c1a984ee3b54f
# os: macos-15 macos-26
# minutes: 25
# Dictation, notes, clipboard, launcher, a muted app, weather, uninstaller, cleaner, an update: the whole app as it is after the merge.
# To be sent again for another version change the first line only.
Z="$PWD/.github/app-test/zones/reg-work"; LIMIT=1430; source "$Z/common.sh"; : > "$W/missed"
section "ready, macOS $OSV"
display_ || echo "NO DISPLAY: this Mac takes no pictures, what follows is judged without them"; echo "Perch here is $(git -C src rev-parse --short=8 HEAD 2>/dev/null || echo unknown)"
quit; for s in ListenEvent PostEvent; do tccutil reset $s dev.perch.Perch; done 2>&1 | sort -u; echo "  Perch has Accessibility alone, as with everybody"
for k in dictation.enabled launcher.enabled launcher.guideShown clips.enabled; do defaults write $D $k -bool true; done
defaults write com.apple.HIToolbox AppleFnUsageType -int 0; caffeinate -dis & CAFF=$!
mkdir -p "$HOME/Documents/Garden"; echo "tulips by the wall" > "$HOME/Documents/Garden/Quillwort plan.txt"
WORDS="elephant piano garden coffee mountain bicycle camera umbrella jacket guitar rocket candle sugar island parrot hammer basil dolphin kitchen winter orange pencil window tiger helmet ticket blanket carpet engine basket button rabbit"
( for w in $WORDS; do say -o "$W/$w.aiff" "Please bring the $w tomorrow."; done ) & A1=$!; build & A2=$!; loopback & A3=$!
( guard 400 "$P" --speech-fetch "$HOME/speech" > "$W/fetch.txt" 2>&1; tail -2 "$W/fetch.txt"; mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/" || echo "NOTE no speech model" ) & A4=$!
wait $A1 $A2 $A3 $A4
for t in mic sound eye hand nt gap.dylib; do [ -x "bin/$t" ] || fail "$t was not built"; done; [ -x "$T/probe" ] || fail "probe was not built"
sound list; sound default LoopOut; sound default LoopIn input; echo "sentences: $(ls "$W"/*.aiff | wc -l | tr -d ' '), ready after $((SECONDS-T0)) s"
# First what several repairs had touched in the same file: dictation, the volumes, the uninstaller, the launcher.
part part-words.sh 200 "dictation"
part part-mute.sh 90 "a muted app"
part part-remove.sh 130 "the uninstaller"
part part-launcher.sh 90 "the launcher"
part part-clips.sh 110 "the clipboard history"
part part-notes.sh 100 "notes"
# The two systems take the rest in another order, so that not the same thing is missed on both.
case "$OSV" in 15*) REST="clean safari weather" ;; *) REST="weather safari clean" ;; esac
for r in $REST; do case $r in clean) part part-clean.sh 190 "the cleaner" ;; safari) part part-safari.sh 70 "the volume of Safari" ;; weather) part part-weather.sh 60 "weather" ;; esac; done
part part-update.sh 95 "an update"
section "end"; kill $CAFF; quit; crashes; grep -v "let go unseen" "$OUT/perch-err.log" | tail -8
echo "not reached: $(tr '\n' ';' < "$W/missed")"; echo "tried $TRIED, counted $COUNTED, void $VOIDS"; [ "$COUNTED" -ge 55 ] || fail "too few tests counted: $COUNTED of at least 55"
