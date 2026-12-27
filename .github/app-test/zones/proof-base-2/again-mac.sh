E=EnableTilingByEdgeDrag; TE=EnableTopTilingByEdgeDrag; WM=com.apple.WindowManager
section "edge tiling of macOS, with a window dragged to the edge"
quit; defaults delete $WM $E 2>/dev/null; defaults delete $WM $TE 2>/dev/null; defaults delete $D tiling.turnedOffSystem 2>/dev/null; defaults write $D tiling.drag -bool false
two() { echo "$(defaults read $WM $E 2>/dev/null || echo unset)/$(defaults read $WM $TE 2>/dev/null || echo unset)"; }
drag_() { back; puppet drag 660 220 0 500 0.8 1; sleep 1.5; fr WinA "Alpha one"; }
A1=$(drag_); echo "before Perch, $(two): $A1"; case "$A1" in *" 701 503") echo "macOS does not tile here, so this shows nothing" ;; esac
start >/dev/null; settings Windows >/dev/null; sleep 1; puppet axpress "Turn It Off for Me" --exact >/dev/null || echo "no button"; sleep 1.2; closewin; A2=$(drag_); echo "turned off by Perch, $(two): $A2"
quit; sleep 0.8; A3=$(drag_); echo "after quitting, $(two): $A3"; shot tiled; [ "$A3" = "$A1" ] && [ "$A2" != "$A1" ] && [ "$(two)" = unset/unset ] && pass "macOS tiles before and after Perch, and not meanwhile" || fail "tiling: [$A1] [$A2] [$A3] $(two)"
defaults delete $D tiling.turnedOffSystem 2>/dev/null; back
section "the super key on Caps Lock reaches the app"
CAPS='"HIDKeyboardModifierMappingSrc":30064771129'; setm() { hidutil property --set '{"UserKeyMapping":[]}' >/dev/null; }; mapped() { hidutil property --get UserKeyMapping | grep -q 30064771129; }
sup() { local n l; back; n=$(keysin WinA); hand super "#11"; sleep 0.4; l=$(grep " KEY " "$OUT/WinA-keys.log" | tail -n "+$((n+1))" | tail -1); echo "$l" | grep -qE "KEY 11 .*flags 1[ef]" && mapped && pass "$1: $l" || fail "$1: [$l] mapped $(mapped && echo yes || echo no)"; }
setm; rm -f "$SUP/shortcuts.json"; back; n=$(keysin WinA); hand super "#11"; sleep 0.3; echo "without Perch: $(newkeys WinA $n)"
defaults write $D keys.super -bool true; defaults write $D keys.superKey capsLock; start >/dev/null; closewin; sup "on"
kill -9 "$(pid)"; pkill -f perch-tweaks-watchdog; sleep 0.5; setm; echo "cleared: $(hidutil property --get UserKeyMapping | tr -d '\n ')"; start >/dev/null; closewin; sup "after the mapping was lost"
tccutil reset ScreenCapture $D >/dev/null; pane "$PERMS"; old=$(pid); puppet axpress "Restart Perch" --exact >/dev/null || echo "no button"; for k in $(seq 1 24); do sleep 0.25; [ -n "$(pid)" ] && [ "$(pid)" != "$old" ] && break; done; sleep 6; [ "$(pid)" != "$old" ] || fail "no restart"; closewin; sup "after Restart Perch"
quit; sleep 1; back; mapped && fail "still mapped after quitting" || pass "Caps Lock is itself after quitting"; defaults write $D keys.super -bool false; setm
section "the switches of the dock in Settings"
rm -f "$SUP/layout.json"; setdock left true 0.5; start >/dev/null; settings General >/dev/null; row() { puppet center "$1" --exact --role AXStaticText | sed 's/.* //'; }; hs() { defaults read $D hideNativeDock 2>/dev/null || echo 1; }
Y=$(row "Hide the system Dock"); echo "row at $Y"; puppet click 1304 $Y; sleep 3; echo "one click: $(hs)"; [ "$(hs)" = 0 ] && want "hiding is off" left/1/0.5 || fail "the switch did not move"; puppet click 1304 $Y; sleep 2; hid "hiding is on"
for i in 1 2 3 4 5 6 7 8 9; do puppet click 1304 $Y; sleep 0.12; done; sleep 5; echo "nine quick clicks: $(hs)"; if [ "$(hs)" = 0 ]; then want "after nine quick clicks, off" left/1/0.5; else hid "after nine quick clicks, on"; fi; shot switches; [ "$(hs)" = 0 ] && { puppet click 1304 $Y; sleep 3; }; hid "on again"
Y=$(row "Use Perch as the dock"); puppet click 1304 $Y; sleep 3; want "Perch's dock is off" left/1/0.5; puppet windows Perch | grep -q '"" layer 20 ' && fail "Perch's dock is still there" || pass "Perch's dock is gone"; shot dock-off; puppet click 1304 $Y; sleep 3; hid "Perch's dock is on"; quit; sleep 0.8; want "quit" left/1/0.5
