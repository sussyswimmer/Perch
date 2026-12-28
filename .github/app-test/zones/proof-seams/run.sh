# app: 9879743fcc820b22b0248e19970355d25056941b f7041d84198fd01a756325965a3c1a984ee3b54f
# os: macos-15 macos-26
# minutes: 25
# The seams between Perch's features: who sees a key first, whatever was switched on last. The version before the repairs runs beside it.
Z="$PWD/.github/app-test/zones/proof-seams"; T0=$SECONDS; LIMIT=1420; LEFT=""; source "$Z/common.sh"; source "$Z/keys.sh"; HERE=$(git -C src rev-parse HEAD); case "$HERE" in f7041d84*) VER=before ;; *) VER=repaired ;; esac
section "ready: $VER, ${HERE:0:8}, macOS $OSV"
quit; for s in ListenEvent PostEvent; do tccutil reset $s dev.perch.Perch; done 2>&1 | sort -u
for k in switcher ring.enabled keys.super keys.quitHold dictation.enabled; do defaults write $D $k -bool true; done
defaults write $D ring.trigger rightOption; defaults write $D keys.superKey rightOption; defaults write $D dictation.key rightCommand; tilekeys
defaults write com.apple.HIToolbox AppleFnUsageType -int 0; defaults write com.apple.universalaccess reduceMotion -bool false; caffeinate -dis & CAFF=$!
for k in EnableTilingByEdgeDrag EnableTopTilingByEdgeDrag; do defaults write com.apple.WindowManager $k -bool false; done
( for x in $WORDS; do for i in 1 2 3; do guard 25 say -o "$W/$x.aiff" "Please bring the $x tomorrow." && break; done; done ) & A1=$!; build & A2=$!; loopback & A3=$!
( guard 400 "$P" --speech-fetch "$HOME/speech" > "$W/fetch.txt" 2>&1; tail -1 "$W/fetch.txt"; mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/" || echo "NOTE no speech model" ) & A4=$!
# None of these may hold up the whole run.
for i in $(seq 1 80); do BUSY=""; for j in sentences:$A1 tools:$A2 microphone:$A3 speech:$A4; do kill -0 ${j#*:} 2>/dev/null && BUSY="$BUSY $j"; done; [ -z "$BUSY" ] && break; [ $((i%20)) = 0 ] && { echo "after $((SECONDS-T0)) s still at:$BUSY"; ps -axo etime,command | grep -E "say -o|swiftc|xcodebuild|git clone|speech-fetch" | grep -v grep | cut -c1-160 | head -8; }; sleep 4; done
for j in $BUSY; do echo "NOTE given up: $j"; kill ${j#*:} 2>/dev/null; done; for t in mic sound hand eye wins flip seam; do [ -x "bin/$t" ] || fail "$t was not built"; done
sound default LoopOut; sound default LoopIn input; echo "sentences $(ls "$W"/*.aiff | wc -l | tr -d ' '), ready after $((SECONDS-T0)) s"
: > "$EV"; : > "$LV"; : > "$TW"; mic watch "$EV" & J1=$!; mic live "$LV" & J2=$!; seam tapwatch "$TW" & J3=$!
if [ $VER = before ]; then alpha; beta; restart; shut; sleep 1; raise WinB; raise WinA; else part a-order.sh 260 "the order of the features"; fi
part a2-access.sh 230 "Accessibility off and on"
# The two systems and the two versions take the rest in the same order; what does not fit is named.
case "$OSV" in 15*) REST="b d e f g h" ;; *) REST="h g f e d b" ;; esac
# Seen already in the first run: what the version before does with the rest.
[ $VER = before ] && REST="f b"
for r in $REST; do case $r in b) part b-start.sh 120 "Swoop and the ring on right Command" ;; d) part d-finder.sh 45 "Escape over Finder" ;; e) part e-covers.sh 75 "Escape during a choice" ;; f) part f-stash.sh 110 "a stashed half and two displays" ;; g) part g-two.sh 90 "two copies" ;; h) part h-stream.sh 110 "how often, and keys meanwhile" ;; esac; done
section "end, second $((SECONDS-T0))"; kill $J1 $J2 $J3 $CAFF 2>/dev/null; quit; crashes; tail -8 "$OUT/perch-err.log"; tally $([ $VER = before ] && echo 24 || echo 60); echo "not reached: ${LEFT:-nothing}"
