# Two copies of Perch, one quits; then the last one
section "two copies of Perch"
CAPS=30064771129; mapped() { hidutil property --get UserKeyMapping | grep -q $CAPS; }
three() { echo "Caps Lock $(mapped && echo mapped || echo plain), clippings $(defaults read -g NSDragAndDropTextDelay 2>/dev/null || echo unset), other devices $(defaults -currentHost read com.apple.coreservices.useractivityd ClipboardSharingEnabled 2>/dev/null || echo unset)"; }
ON="Caps Lock mapped, clippings -1, other devices 0"
copies() { pgrep -x Perch | wc -l | tr -d ' '; }
for k in dictation.enabled ring.enabled; do defaults write $D $k -bool false; done
quit; sleep 1; hidutil property --set '{"UserKeyMapping":[]}' >/dev/null; for k in keys.super system.noTextClippings files.noUniversalClipboard; do defaults write $D $k -bool false; done; start; shut; quit; sleep 1; BEFORE="$(three)"; echo "    before Perch: $BEFORE"
for k in keys.super system.noTextClippings files.noUniversalClipboard; do defaults write $D $k -bool true; done; defaults write $D keys.superKey capsLock
two_() { # two_ first|second : which of the copies quits
  local a b q s; try "two copies, the $1 one quits"; alive || start; shut; had "the one alone has all three set" upto 8 eval '[ "$(three)" = "$ON" ]'; a=$(pid); open -n -a /Applications/Perch.app; sleep 6; had "two run" eq "$(copies)" 2; b=$(pgrep -x Perch | grep -vx "$a" | head -1); had "all three are set" eq "$(three)" "$ON"
  if [ "$1" = first ]; then q=$a; s=$b; else q=$b; s=$a; fi; seam quit $q; did "that one is gone" upto 10 eval "! kill -0 $q 2>/dev/null"; did "the other one runs" kill -0 $s; for i in 1 2 3 4 5 6 7 8; do echo "    after $i s: $(three)"; [ $i = 2 ] && [ "$1" = first ] && saw "Caps Lock is kept" mapped; sleep 0.8; done
  saw "all three are set within a few seconds" eq "$(three)" "$ON"; sleep 3; saw "and stay so" eq "$(three)" "$ON"; }
two_ second; two_ first
try "the last one quits"; had "one runs" eq "$(copies)" 1; had "all three are set" eq "$(three)" "$ON"; L=$(pid); quit; did "none runs" not alive; sleep 2; echo "    $(three)"; saw "all is as before Perch" eq "$(three)" "$BEFORE"
for k in keys.super system.noTextClippings files.noUniversalClipboard; do defaults write $D $k -bool false; done; hidutil property --set '{"UserKeyMapping":[]}' >/dev/null
defaults write $D keys.superKey rightOption; for k in keys.super dictation.enabled ring.enabled; do defaults write $D $k -bool true; done; start; shut
