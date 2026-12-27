# app: 778577c247e9349862662302984937bb4e37249f
# os: macos-15 macos-26
# minutes: 25
source .github/app-test/zones/proof-talk/common.sh
for t in bin/hand bin/eye libhook.dylib; do [ -f $t ] || { echo "without $t nothing can be judged"; return 1; }; done
for f in swoop key ai editor rest; do source "$Z/part-$f.sh"; done
# TALK_ONLY names parts to run alone; without it the order is what would hurt a person most
mykeychain; swoopset; defaults write $D clips.enabled -bool true; for k in launcher.enabled launcher.guideShown shortcuts.enabled; do defaults write $D $k -bool true; done; defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false; defaults write -g NSAutomaticCapitalizationEnabled -bool false; defaults write -g NSAutomaticPeriodSubstitutionEnabled -bool false; allback; sleep 1
hstart; [ $HOOK = 1 ] || hookplist; closewin; typekey made-up-claude; served; echo "macOS $(sw_vers -productVersion), the hook: $(grep -c loaded /tmp/hook.txt 2>/dev/null)"
# macos-26 has seen most of this in run 52129286511, so what was open there or was repaired since comes first
if [ "$OS" -ge 26 ]; then ORDER="part_first asks_safari part_key part_ai part_late asks_chrome part_limit part_clips part_snaps part_front part_stop editorset_ part_words part_undo part_esc part_pixels part_shelf part_looks part_hidden"
else ORDER="part_first asks_safari part_front part_stop part_key part_ai part_late asks_chrome part_limit part_hidden part_shelf part_looks part_reopen part_clips editorset_ part_words part_undo part_esc part_pixels part_snaps"; fi
asks_safari() { part_asks Safari; pkill -x Safari; }
asks_chrome() { part_asks Chrome "acts numbers card total"; pkill -x "Google Chrome"; }
editorset_() { quit || force; editorset; hstart; closewin; }
step() { local w; w=$(echo $ORDER | cut -d' ' -f$1); [ -n "$w" ] || return; room 25 "$w" || return; echo; echo "##### $w at $((SECONDS-T0)) s"; $w; echo "##### $w ends at $((SECONDS-T0)) s: tried $TRIED, counted $COUNTED, void $VOIDS"; }
# each on a line of its own: a slip in one part must not take the others with it
step 1
step 2
step 3
step 4
step 5
step 6
step 7
step 8
step 9
step 10
step 11
step 12
step 13
step 14
step 15
step 16
step 17
step 18
step 19
step 20
section "end"; kill $ASKER $STUB 2>/dev/null; quit || force; crashes; head -20 "$OUT/perch-err.log"; cat "$OUT/stub-err.txt" | head
echo "TRIED $TRIED COUNTED $COUNTED VOID $VOIDS"; [ "$COUNTED" -ge 40 ] && [ $((VOIDS*5)) -le "$TRIED" ] || fail "too few steps counted"
