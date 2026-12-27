# What Perch changes in macOS, after a crash.
section "E1 Caps Lock"
hid() { hidutil property --get UserKeyMapping | tr -d '\n '; echo; }
CAPS=30064771129; F18=30064771181; clear() { hidutil property --set '{"UserKeyMapping":[]}' >/dev/null; }
mapped() { hid | grep -q "$CAPS"; }
on keys.super; clear
for t in 1 2; do
try "a crash with the super key on ($t)"; start; closewin; sleep 2; had "Caps Lock is mapped" mapped; force; did "Perch is gone" not alive; for i in $(seq 1 16); do mapped || break; sleep 0.5; done; hid; saw "Caps Lock is itself again" not mapped
try "the Mac restarted after a crash, Perch opens ($t)"; clear; had "nothing is mapped" not mapped; had "the option is on" eq "$(defaults read $D keys.super)" 1; start; closewin; sleep 3; did "Perch runs" alive; hid; saw "Caps Lock works as the super key" mapped
try "Perch quits ($t)"; had "Caps Lock is mapped" mapped; quit; did "Perch is gone" not alive; sleep 1; saw "Caps Lock is itself again" not mapped
done
try "another tool has a key too"; start; closewin; sleep 2; had "Caps Lock is mapped" mapped; hidutil property --set "{\"UserKeyMapping\":[{\"HIDKeyboardModifierMappingSrc\":0x700000039,\"HIDKeyboardModifierMappingDst\":0x70000006D},{\"HIDKeyboardModifierMappingSrc\":0x700000064,\"HIDKeyboardModifierMappingDst\":0x700000035}]}" >/dev/null; had "the other key is mapped" has "$(hid)" 30064771172; quit; did "Perch is gone" not alive; sleep 1; hid; saw "Caps Lock is itself again" not mapped; saw "the other key stays" has "$(hid)" 30064771172
off keys.super; clear

section "E2 edge tiling"
one2() { echo "$(defaults read com.apple.WindowManager EnableTilingByEdgeDrag 2>/dev/null || echo unset)/$(defaults read com.apple.WindowManager EnableTopTilingByEdgeDrag 2>/dev/null || echo unset)"; }
for v in unset 1; do
try "macOS tiling off for Perch, a crash, and a quit later (it was $v)"; for k in EnableTilingByEdgeDrag EnableTopTilingByEdgeDrag; do if [ $v = unset ]; then defaults delete com.apple.WindowManager $k 2>/dev/null; else defaults write com.apple.WindowManager $k -bool true; fi; done; [ $v = unset ] && WANT=unset/unset || WANT=1/1
had "it is $v" eq "$(one2)" $WANT; start; pane Windows; press "Turn It Off for Me"; sleep 1; had "it is off" eq "$(one2)" 0/0; force; had "Perch is gone" not alive; sleep 4; echo "after the crash: $(one2)"
start; closewin; quit; did "Perch was opened and quit" not alive; saw "it is as it was" eq "$(one2)" $WANT; defaults delete $D tiling.turnedOffSystem 2>/dev/null; done
defaults delete com.apple.WindowManager EnableTilingByEdgeDrag 2>/dev/null; defaults delete com.apple.WindowManager EnableTopTilingByEdgeDrag 2>/dev/null
