# The permission taken from a running Perch, as in the run that froze the keyboard, and switched off and on at once.
source .github/app-test/zones/windows/common.sh
defaults write com.apple.WindowManager EnableTilingByEdgeDrag -bool false; defaults write com.apple.WindowManager EnableTopTilingByEdgeDrag -bool false
tilekeys; start; closewin
sed '/^section "a click on an app in the dock, twice"/,$d' $Z/part-gone.sh > /tmp/gone.sh; source /tmp/gone.sh
section "off and on again within a second"
for t in finder.cut dictation.enabled all; do echo "- $t"; if [ "$t" = all ]; then only $ALL; else only $t; fi; fresh; come
  tccutil reset Accessibility dev.perch.Perch >/dev/null; sleep 0.4; giveback; for i in 1 2 3 4 5 6 7 8; do come; sleep 0.6; done; words WinA "off and on, $t"; clicks WinA "off and on, $t"; hand taps Perch | cut -c1-90; hand cmdtab tab | tail -1; done
section "off, then on after ten seconds"
only $ALL; fresh; tccutil reset Accessibility dev.perch.Perch >/dev/null; sleep 10; come; echo "  taps $(hand taps Perch | grep -c ' on ')"; giveback; for i in 1 2 3 4 5; do sleep 2; echo "  taps $(hand taps Perch | grep -c ' on ')"; done; words WinA "on again"; hand state
section "Perch stands still for 25 s"
kill -STOP $(pid); sleep 25; come; kill -CONT $(pid); sleep 4; echo "  taps $(hand taps Perch | grep -c ' on ')"; words WinA "after standing still"; hand state
section "Caps Lock after a sudden end"
caps() { hidutil property --get UserKeyMapping | tr -d ' \n'; echo; }
only; defaults write $D keys.super -bool true; quit; start >/dev/null; sleep 3; echo "  on: $(caps)"; caps | grep -q 30064771129 && pass "Caps Lock is mapped" || fail "Caps Lock is not mapped"
force; sleep 4; echo "  after kill -9: $(caps)"; caps | grep -q 30064771129 && fail "Caps Lock stays mapped after kill -9" || pass "Caps Lock is back after kill -9"
start >/dev/null; sleep 3; force; open -a /Applications/Perch.app; sleep 7; caps | grep -q 30064771129 && pass "opened again at once: mapped" || fail "opened again at once: not mapped"
hidutil property --set '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":30064771129,"HIDKeyboardModifierMappingDst":30064771181},{"HIDKeyboardModifierMappingSrc":30064771300,"HIDKeyboardModifierMappingDst":30064771302}]}' >/dev/null
quit; sleep 1; echo "  another tool's mapping of another key after quit: $(caps)"; caps | grep -q 30064771300 && pass "the other tool's key stays" || fail "the other tool's key is gone"
hidutil property --set '{"UserKeyMapping":[]}' >/dev/null; defaults write $D keys.super -bool false; wquit WinA WinB
