# The dock, minimized windows and the red button.
st() { hand mins "$1" | grep -oE '=[01]' | tr -d '=\n'; }                 # 1 for each window in the Dock, by title
until_() { local i w="$1"; shift; for i in $(seq 1 14); do [ "$("$@")" = "$w" ] && return 0; sleep 0.3; done; echo "[$("$@")] and [$w]"; return 1; }
tile() { puppet clickon "$1" --role AXButton; sleep 0.4; }
quitall() { local a; for a in "$@"; do osascript -e "tell application \"$a\" to quit" >/dev/null 2>&1; done; sleep 0.8; }
shut() { local i; for i in 1 2 3; do [ "$(puppet front)" = Perch ] && { puppet key cmd+w; sleep 0.4; }; sleep 0.2; done; }
infront() { until_ "$1" puppet front; }
shown() { hand list | grep -cE "^[0-9]+ $1 "; }
more_keys() { python3 - "$SUP/shortcuts.json" <<'P'
import json, sys
l = json.load(open(sys.argv[1]))
l += [{"id": "c" + v, "combo": {"code": k, "mods": 256+512+2048+4096}, "action": {"kind": "command", "value": v}} for v, k in dict(minimizeall=40, unminimizeall=45, minimizeothers=46, minimizeappothers=47).items()]
json.dump(l, open(sys.argv[1], "w"))
P
}
mkdir -p ~/docs; for n in one two three four five; do echo $n > ~/docs/$n.txt; done
docs() { local n f=(); for n in "$@"; do f+=("$HOME/docs/$n.txt"); done; open -a TextEdit "${f[@]}"; until_ $# doccount; sleep 0.8; }
doccount() { hand mins TextEdit | grep -oE '=[01]' | grep -c .; }

section "A1 a click on an app in the dock"
wopen WinB "Beta:200,300,520,360"
defaults write $D showRunning -bool true; defaults write $D windows.dockMinimize -bool true; tilekeys; more_keys; start; shut; docs one two three; hand mins TextEdit; hand raise TextEdit one.txt; sleep 0.5
for r in 1 2; do
try "three documents, the click that puts them away ($r)"; had "TextEdit is in front" infront TextEdit; had "all three are open" eq "$(st TextEdit)" 000; tile TextEdit; until_ 111 st TextEdit >/dev/null; saw "all three are in the Dock" eq "$(st TextEdit)" 111
try "the click that brings them back ($r)"; had "all three are in the Dock" eq "$(st TextEdit)" 111; tile TextEdit; sleep 1.5; did "something came back" has "$(st TextEdit)" 0; saw "all three came back" eq "$(st TextEdit)" 000; saw "TextEdit is in front" infront TextEdit; [ $r = 1 ] && shot dock-back; hand raise TextEdit one.txt; sleep 0.4
done
try "one in the Dock, two open, another app in front"; hand put TextEdit two.txt AXMinimized true >/dev/null; sleep 1; hand raise WinB Beta; had "only two.txt is in the Dock" eq "$(hand mins TextEdit)" "one.txt=0 three.txt=0 two.txt=1"; had "WinB is in front" infront WinB; tile TextEdit; did "TextEdit came forward" infront TextEdit; sleep 1; saw "two.txt stays in the Dock" eq "$(hand mins TextEdit)" "one.txt=0 three.txt=0 two.txt=1"
try "the same with the app hidden"; puppet key cmd+h; sleep 1; had "TextEdit is hidden" eq "$(hand hidden TextEdit)" true; tile TextEdit; did "TextEdit came forward" infront TextEdit; sleep 1; did "and is not hidden" eq "$(hand hidden TextEdit)" false; saw "two.txt stays in the Dock" eq "$(hand mins TextEdit)" "one.txt=0 three.txt=0 two.txt=1"
hand put TextEdit two.txt AXMinimized false >/dev/null; sleep 0.8; quitall TextEdit; docs one
try "with the Fonts panel open"; hand raise TextEdit one.txt; puppet key cmd+t; sleep 1.5; had "the panel is there" has "$(puppet windows TextEdit)" 'Fonts'; had "one.txt is open" has "$(hand mins TextEdit)" 'one.txt=0'; F1=$(shown TextEdit); tile TextEdit; sleep 1.5; did "one.txt went into the Dock" has "$(hand mins TextEdit)" 'one.txt=1'; hand mins TextEdit; saw "the panel did not" not has "$(hand mins TextEdit)" 'Fonts=1'; shot fonts
quitall TextEdit; docs one
for r in 1 2; do try "with the Open dialog, Minimize All Windows ($r)"; hand put TextEdit one.txt AXMinimized false >/dev/null; sleep 0.8; hand raise TextEdit one.txt; sleep 0.4; puppet key cmd+o; until_ 2 shown TextEdit >/dev/null; hand list | grep TextEdit; hand mins TextEdit; had "document and dialog are there" eq "$(shown TextEdit)" 2; hand hot 40; sleep 2; hand mins TextEdit; did "one.txt went into the Dock" has "$(hand mins TextEdit)" 'one.txt=1'; saw "the dialog stays" eq "$(shown TextEdit)" 1; [ $r = 1 ] && shot dialog; hand raise TextEdit Open; puppet key esc; sleep 0.8; done; quitall TextEdit

section "A2 Minimize All and Unminimize All Windows"
wopen WinH "Hid:300,300,500,400"; hand put WinH Hid AXMinimized true >/dev/null; sleep 0.8; hand raise WinB Beta; osascript -e 'tell application "System Events" to set visible of process "WinH" to false' >/dev/null
mkdir -p ~/docs/a ~/docs/b; osascript -e 'tell application "Finder" to close every window' -e 'tell application "Finder" to open (path to home folder)' -e 'tell application "Finder" to make new Finder window' >/dev/null 2>&1; docs one two three four five
fst() { echo "$(st TextEdit) $(st Finder | tr -d '\n' | cut -c1-2) $(st WinB)"; }; fst
try "five documents, two Finder windows and one more"; had "all are open" eq "$(fst)" "00000 00 0"; had "WinH is hidden, its window in the Dock" eq "$(hand hidden WinH) $(st WinH)" "true 1"; hand hot 40; until_ "11111 11 1" fst; sleep 0.5; saw "Minimize All puts all of them away" eq "$(fst)" "11111 11 1"
try "Unminimize All Windows"; had "all are in the Dock" eq "$(fst)" "11111 11 1"; hand hot 45; until_ "00000 00 0" fst; saw "all eight are back" eq "$(fst)" "00000 00 0"; saw "the hidden app stays hidden, its window in the Dock" eq "$(hand hidden WinH) $(st WinH)" "true 1"; shot all-back
quitall TextEdit; osascript -e 'tell application "Finder" to close every window' >/dev/null 2>&1; wquit WinH

section "A3 coming back to an app"
wopen WinA "Alpha one:300,200,700,500" "Alpha two:350,260,640,420" "Alpha three:420,320,600,380"; defaults write $D windows.dockMinimize -bool false; defaults write $D windows.unminimize -bool true
away() { local w; for w in "Alpha two" "Alpha three" "Alpha one"; do hand put WinA "$w" AXMinimized false >/dev/null; done; sleep 0.8; hand raise WinA "Alpha one"; for w in "Alpha two" "Alpha three" "Alpha one"; do hand put WinA "$w" AXMinimized true >/dev/null; sleep 0.3; done; sleep 0.8; hand raise WinB Beta; sleep 0.4; }
SW=$(defaults read $D switcher 2>/dev/null); echo "switcher was [$SW]"
for v in true false; do defaults write $D windows.unminimizeAll -bool $v; defaults write $D switcher -bool false; restart; shut
for r in 1 2; do try "back with the Command-Tab of macOS, every window: $v ($r)"; away; had "all three are in the Dock" eq "$(st WinA)" 111; had "WinB is in front" infront WinB; puppet hold cmd -- tab 0.5; sleep 2; did "WinA came forward" infront WinA; echo "    $(hand mins WinA)"; if [ $v = true ]; then saw "all three came back" eq "$(st WinA)" 000; else saw "one came back" eq "$(st WinA | tr -d 1 | wc -c | tr -d ' ')" 1; fi; done; done
defaults write $D windows.unminimizeAll -bool true; defaults write $D switcher -bool true; restart; shut
for r in 1 2 3; do try "one card of Perch's switcher ($r)"; away; had "all three are in the Dock" eq "$(st WinA)" 111; had "WinB is in front" infront WinB
R=$(hand cmdtab tab t h r e e | grep marked | tail -1); echo "$R"; sleep 2; did "the card of Alpha three was chosen" has "$R" 'Alpha three'; did "WinA came forward" infront WinA; echo "    $(hand mins WinA)"; saw "only that window came back" eq "$(hand mins WinA)" "Alpha one=1 Alpha three=0 Alpha two=1"; done
defaults write $D windows.unminimize -bool false; asks after-A3

section "A4 the red button"
defaults write $D windows.redHides -bool true; defaults write $D windows.redHidesApps "test.WinA"; restart; shut; for w in "Alpha two" "Alpha three" "Alpha one"; do hand put WinA "$w" AXMinimized false >/dev/null; done; sleep 0.8
hand raise WinA "Alpha three"; puppet click $(hand button WinA "Alpha three" AXCloseButton); sleep 0.8; hand put WinA "Alpha one" AXMinimized true >/dev/null; sleep 1; hand raise WinA "Alpha two"; hand mins WinA
try "one window open, one in the Dock"; had "so it is" eq "$(hand mins WinA)" "Alpha one=1 Alpha two=0"; puppet click $(hand button WinA "Alpha two" AXCloseButton); sleep 1.5; did "the window closed" eq "$(hand mins WinA)" "Alpha one=1"; saw "WinA is not hidden" eq "$(hand hidden WinA)" false
try "the last window"; hand put WinA "Alpha one" AXMinimized false >/dev/null; sleep 1; hand raise WinA "Alpha one"; had "one window is open" eq "$(hand mins WinA)" "Alpha one=0"; puppet click $(hand button WinA "Alpha one" AXCloseButton); sleep 1.5; did "the click arrived" not has "$(hand list)" 'WinA "Alpha one"'; saw "WinA is hidden" eq "$(hand hidden WinA)" true
defaults write $D windows.redHides -bool false; wquit WinA
