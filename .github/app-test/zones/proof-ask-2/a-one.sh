# Temporary: the steps of an earlier run in which many questions stood, first part.
section "A1 a click on an app in the dock"
wopen WinB "Beta:200,300,520,360"; docs one two three; hand mins TextEdit
defaults write $D showRunning -bool true; defaults write $D windows.dockMinimize -bool true; tilekeys; more_keys; start; closewin; hand raise TextEdit one.txt; sleep 0.5
for r in 1 2; do
try "three documents, the click that puts them away ($r)"; had "TextEdit is in front" infront TextEdit; had "all three are open" eq "$(st TextEdit)" 000; tile TextEdit; until_ 111 st TextEdit >/dev/null; saw "all three are in the Dock" eq "$(st TextEdit)" 111
try "the click that brings them back ($r)"; had "all three are in the Dock" eq "$(st TextEdit)" 111; tile TextEdit; sleep 1.5; did "something came back" has "$(st TextEdit)" 0; saw "all three came back" eq "$(st TextEdit)" 000; saw "TextEdit is in front" infront TextEdit; [ $r = 1 ] && shot dock-back; hand raise TextEdit one.txt; sleep 0.4
done
try "one in the Dock, two open, another app in front"; hand put TextEdit two.txt AXMinimized true >/dev/null; sleep 1; hand raise WinB Beta; had "only two.txt is in the Dock" eq "$(hand mins TextEdit)" "one.txt=0 three.txt=0 two.txt=1"; had "WinB is in front" infront WinB; tile TextEdit; did "TextEdit came forward" infront TextEdit; sleep 1; saw "two.txt stays in the Dock" eq "$(hand mins TextEdit)" "one.txt=0 three.txt=0 two.txt=1"
try "the same with the app hidden"; puppet key cmd+h; sleep 1; had "TextEdit is hidden" eq "$(hand hidden TextEdit)" true; tile TextEdit; did "TextEdit came forward" infront TextEdit; sleep 1; did "and is not hidden" eq "$(hand hidden TextEdit)" false; saw "two.txt stays in the Dock" eq "$(hand mins TextEdit)" "one.txt=0 three.txt=0 two.txt=1"
hand put TextEdit two.txt AXMinimized false >/dev/null; sleep 0.8; quitall TextEdit; docs one
try "with the Fonts panel open"; hand raise TextEdit one.txt; puppet key cmd+t; sleep 1.5; had "the panel is there" has "$(puppet windows TextEdit)" 'Fonts'; had "one.txt is open" has "$(hand mins TextEdit)" 'one.txt=0'; F1=$(shown TextEdit); tile TextEdit; sleep 1.5; did "one.txt went into the Dock" has "$(hand mins TextEdit)" 'one.txt=1'; hand mins TextEdit; saw "the panel did not" not has "$(hand mins TextEdit)" 'Fonts=1'; shot fonts
tile TextEdit; sleep 1; puppet key cmd+t; sleep 0.5
try "with the Open dialog, Minimize All Windows"; hand put TextEdit one.txt AXMinimized false >/dev/null; sleep 0.8; hand raise TextEdit one.txt; puppet key cmd+o; sleep 2; E=$(shown TextEdit); had "document and dialog are there" test "$E" -ge 2; hand hot 40; sleep 2; hand list | grep TextEdit; hand mins TextEdit; did "one.txt went into the Dock" has "$(hand mins TextEdit)" 'one.txt=1'; saw "the dialog stays" eq "$(shown TextEdit)" $((E-1)); shot dialog; puppet key esc; sleep 0.5; quitall TextEdit; quitall TextEdit

nq "after A1"
section "A2 Minimize All and Unminimize All Windows"
wopen WinH "Hid:300,300,500,400"; hand put WinH Hid AXMinimized true >/dev/null; sleep 0.8; hand raise WinB Beta; osascript -e 'tell application "System Events" to set visible of process "WinH" to false' >/dev/null
mkdir -p ~/docs/a ~/docs/b; osascript -e 'tell application "Finder" to close every window' -e 'tell application "Finder" to open (path to home folder)' -e 'tell application "Finder" to make new Finder window' >/dev/null 2>&1; docs one two three four five
fst() { echo "$(st TextEdit) $(st Finder | tr -d '\n' | cut -c1-2) $(st WinB)"; }; fst
try "five documents, two Finder windows and one more"; had "all are open" eq "$(fst)" "00000 00 0"; had "WinH is hidden, its window in the Dock" eq "$(hand hidden WinH) $(st WinH)" "true 1"; hand hot 40; until_ "11111 11 1" fst; sleep 0.5; saw "Minimize All puts all of them away" eq "$(fst)" "11111 11 1"
try "Unminimize All Windows"; had "all are in the Dock" eq "$(fst)" "11111 11 1"; hand hot 45; until_ "00000 00 0" fst; saw "all eight are back" eq "$(fst)" "00000 00 0"; saw "the hidden app stays hidden, its window in the Dock" eq "$(hand hidden WinH) $(st WinH)" "true 1"; shot all-back
quitall TextEdit; osascript -e 'tell application "Finder" to close every window' >/dev/null 2>&1; wquit WinH
nq "after A2"
