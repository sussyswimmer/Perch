# Temporary: the same, second part: coming back to an app, and the red button.
[ -n "$(shown WinB)" ] && [ "$(shown WinB)" != 0 ] || wopen WinB "Beta:200,300,520,360"
section "A3 coming back to an app"
wopen WinA "Alpha one:300,200,700,500" "Alpha two:350,260,640,420" "Alpha three:420,320,600,380"; defaults write $D windows.dockMinimize -bool false; defaults write $D windows.unminimize -bool true
for v in true false; do defaults write $D windows.unminimizeAll -bool $v; restart; closewin
for r in 1 2; do try "back with Command-Tab, every window: $v ($r)"; for w in "Alpha two" "Alpha three" "Alpha one"; do hand put WinA "$w" AXMinimized false >/dev/null; done; sleep 0.8; hand raise WinA "Alpha one"; for w in "Alpha two" "Alpha three" "Alpha one"; do hand put WinA "$w" AXMinimized true >/dev/null; sleep 0.3; done; sleep 0.8; hand raise WinB Beta; had "all three are in the Dock" eq "$(st WinA)" 111; had "WinB is in front" infront WinB
R=$(hand cmdtab tab a l p h a | grep marked | tail -1); echo "$R"; sleep 2; did "a card of WinA was chosen" has "$R" WinA; did "WinA came forward" infront WinA; echo "    $(hand mins WinA)"; if [ $v = true ]; then saw "all three came back" eq "$(st WinA)" 000; else saw "one came back" eq "$(st WinA | tr -d 1 | wc -c | tr -d ' ')" 1; fi; nq "switcher, $v ($r)"; done; done
defaults write $D windows.unminimize -bool false

section "A4 the red button"
defaults write $D windows.redHides -bool true; defaults write $D windows.redHidesApps "test.WinA"; restart; closewin; for w in "Alpha two" "Alpha three" "Alpha one"; do hand put WinA "$w" AXMinimized false >/dev/null; done; sleep 0.8
hand raise WinA "Alpha three"; puppet click $(hand button WinA "Alpha three" AXCloseButton); sleep 0.8; hand put WinA "Alpha one" AXMinimized true >/dev/null; sleep 1; hand raise WinA "Alpha two"; hand mins WinA
try "one window open, one in the Dock"; had "so it is" eq "$(hand mins WinA)" "Alpha one=1 Alpha two=0"; puppet click $(hand button WinA "Alpha two" AXCloseButton); sleep 1.5; did "the window closed" eq "$(hand mins WinA)" "Alpha one=1"; saw "WinA is not hidden" eq "$(hand hidden WinA)" false
try "the last window"; hand put WinA "Alpha one" AXMinimized false >/dev/null; sleep 1; hand raise WinA "Alpha one"; had "one window is open" eq "$(hand mins WinA)" "Alpha one=0"; puppet click $(hand button WinA "Alpha one" AXCloseButton); sleep 1.5; did "the click arrived" not has "$(hand list)" 'WinA "Alpha one"'; saw "WinA is hidden" eq "$(hand hidden WinA)" true
defaults write $D windows.redHides -bool false; wquit WinA
nq "after A4"
