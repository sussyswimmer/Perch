# app: ab2ba6d8c32420ff58263620704c71986efe57ea 326ddece25d991a93b8195f1def278023f38ea12
# os: macos-26 macos-15
# minutes: 25
source .github/app-test/zones/last-talk/common.sh
display_() { local i; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do /usr/sbin/screencapture -x /tmp/there.png 2>/dev/null; [ -s /tmp/there.png ] && return 0; caffeinate -u -t 2; puppet move $((500+i)) 500; sleep 5; done; return 1; }
display_ || { echo "NO DISPLAY: this Mac shows nothing, so nothing can be judged"; puppet screens; kill $ASKER $STUB; return 1; }
for t in bin/hand bin/eye libhook.dylib; do [ -f $t ] || { echo "without $t nothing can be judged"; kill $ASKER $STUB; return 1; }; done
for f in swoop key ai editor rest long open more; do source "$Z/part-$f.sh"; done
VERSION=$(git -C src rev-parse --short=7 HEAD 2>/dev/null || echo unknown); [ "$VERSION" = 326ddec ] && SHORT=1 || SHORT=0
mykeychain; swoopset; defaults write $D updates.checkedAt -float "$(date +%s)"; defaults write $D clips.enabled -bool true; for k in launcher.enabled launcher.guideShown shortcuts.enabled; do defaults write $D $k -bool true; done; defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false; defaults write -g NSAutomaticCapitalizationEnabled -bool false; defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false; allback; sleep 1
hstart; [ $HOOK = 1 ] || hookplist; closewin; typekey made-up-claude; served; echo "macOS $(sw_vers -productVersion), Perch $VERSION, the hook: $(grep -c loaded /tmp/hook.txt 2>/dev/null)"
if [ $SHORT = 1 ]; then ORDER="part_more asks_chrome"
elif [ "$OS" = 26 ]; then ORDER="part_more asks_safari asks_chrome part_music part_talk part_first part_open"
else ORDER="part_more part_talk part_due asks_safari asks_chrome part_open"; fi
FIRSTPAGES="first firstkey first firstkey"; [ "$OS" = 26 ] || KINDPAGES="news paidnews"
[ -z "${TALK_ONLY:-}" ] || ORDER="$TALK_ONLY"
asks_safari() { part_asks Safari "over news wake agreed swap"; nosafari; }
# four fresh starts of Chrome: the first step in each is made while Chrome names nothing yet
CHROMES=0
CHROMEPAGES=(wake first "swap over" "agreed firstkey card total onenumber news contact profile plain bare swap"); [ $SHORT = 0 ] || CHROMEPAGES=(over swap)
asks_chrome() { local p; for p in "${CHROMEPAGES[@]}"; do room 40 "Chrome, $p" || return; pkill -f "Google Chrome"; sleep 1.5; part_asks Chrome "$p"; done; pkill -f "Google Chrome"; }
editorset_() { quit || force; editorset; hstart; closewin; }
# each part has a shell of its own, so that a slip in one does not take the others with it, and a time after which it is stopped
most() { case "$1" in part_long) echo 470 ;; part_more|part_talk) echo 280 ;; part_key|part_first) echo 260 ;; asks_chrome) echo 620 ;; part_open|part_kinds) echo 230 ;; *) echo 170 ;; esac; }
KIDS() { local k; for k in $(pgrep -P "$1"); do KIDS "$k"; echo "$k"; done; }
for PART in $ORDER; do
  room 25 "$PART" || continue
  echo; echo "##### $PART at $((SECONDS-T0)) s"; keep; rm -f /tmp/ended
  ( $PART; keep; touch /tmp/ended ) & RUNS=$!; END=$((SECONDS+$(most $PART)))
  while kill -0 $RUNS 2>/dev/null; do [ $SECONDS -lt $END ] || { echo "$PART TAKES TOO LONG and is stopped"; shot "too-long-$PART"; kill -9 $(KIDS $RUNS) $RUNS 2>/dev/null; kill -CONT $ASKER 2>/dev/null; rm -f /tmp/stall /tmp/hand /tmp/fields; break; }; command sleep 0.5; done
  wait $RUNS 2>/dev/null; . /tmp/kept; [ -f /tmp/ended ] || { echo "part $PART did not come to its end"; [ "$(agent)" = 0 ] || answer deny; newkey; }; echo "##### $PART ends at $((SECONDS-T0)) s: tried $TRIED, counted $COUNTED, void $VOIDS"
done
section "end"; cp /tmp/trace.txt "$OUT/trace.txt"; kill $ASKER $STUB 2>/dev/null; quit || force; crashes; head -20 "$OUT/perch-err.log"; head "$OUT/stub-err.txt"
echo "TRIED $TRIED COUNTED $COUNTED VOID $VOIDS"; { [ $SHORT = 1 ] || [ "$COUNTED" -ge 10 ]; } && [ $((VOIDS*5)) -le "$TRIED" ] || fail "too few steps counted"
