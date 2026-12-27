section "switcher: the windows"
mkdir -p ~/docs; echo one > ~/docs/one.txt; echo two > ~/docs/two.txt; sips -s format png /System/Library/CoreServices/DefaultDesktop.heic --out ~/docs/pic.png -Z 600 >/dev/null 2>&1 || screencapture -x -R0,0,600,400 ~/docs/pic.png
wopen WinA "Alpha one:100,100,700,500" "Alpha two:300,150,640,420" "Twin:500,200,600,400" "Twin:560,260,500,300"
wopen WinB "Beta one:200,300,520,360" "Beta two:900,120,560,380"
wopen WinC "Gamma one:1000,300,500,400" "Gamma two:1100,400,520,300"
open -a TextEdit ~/docs/one.txt ~/docs/two.txt; sleep 1.5; open -a Preview ~/docs/pic.png; sleep 1.5; open ~/docs; sleep 1; open -a Terminal; sleep 2
hand put WinB "Beta two" AXMinimized true; sleep 0.8
hand raise WinC "Gamma one"; puppet key cmd+h; sleep 0.8
hand raise WinA "Alpha one"
hand list; hand spaces; "$P" --switcher-list
shot windows
section "switcher: every card, forward"
N=$("$P" --switcher-list | grep -c '^[wa][0-9]'); echo "$N cards"
hand cmdtab tab cards shot:sw-panel esc
for k in $(seq 1 $((N-1))); do echo "- $k times Tab"; T=(); for j in $(seq 1 $k); do T+=(tab); done; hand cmdtab "${T[@]}" | tail -3; [ $k = 3 ] && { hand put WinB "Beta two" AXMinimized true >/dev/null; }; done
section "switcher: backwards, arrows, pointer, Return, Escape"
hand raise WinA "Alpha one"
for w in "stab" "stab stab" "tab tab tab stab" "tab right right left" "tab down" "tab down up" "tab down down right" "tab \`" "tab tab return" "tab tab tab esc"; do echo "- $w"; hand cmdtab $w | tail -3; done
echo "- hover 4"; hand cmdtab tab hover:4 | tail -3; echo "- click 5"; hand cmdtab tab click:5; echo "- click 2"; hand cmdtab tab click:2; puppet move 960 700
echo "- pointer resting where the panel opens"; hand cmdtab tab | tail -3; puppet move 300 700
section "switcher: quick taps"
hand raise WinB "Beta one"; hand raise WinA "Alpha one"; hand front
for k in $(seq 1 8); do hand cmdtab quick tab | tail -1; done
echo "- two windows of one app"; hand raise WinA "Alpha two"; hand raise WinA "Alpha one"; for k in 1 2 3 4; do hand cmdtab quick tab | tail -1; done
echo "- the twins"; hand cmdtab tab tab cards >/dev/null; "$P" --switcher-list | grep WinA; for id in $(hand list | grep Twin | cut -d' ' -f1); do hand raise WinB "Beta one"; "$P" --switcher-go "$id"; echo "exit $?"; done
echo "- quick double and triple"; hand cmdtab quick tab tab | tail -1; hand cmdtab quick tab tab tab | tail -1
echo "- filter"; hand cmdtab tab g a m m shot:sw-filter cards | tail -6; hand cmdtab tab t w i n | tail -3; hand cmdtab tab b e t a delete delete | tail -3
echo "- close and quit from the panel"; hand cmdtab tab b e t a esc; hand raise WinB "Beta one"; hand raise WinA "Alpha one"; hand cmdtab tab w sleep:0.5 cards | tail -20; hand list | grep WinB; hand state
section "switcher: another desktop and full screen"
hand spaces; open -a "Mission Control"; sleep 2; shot mission; puppet move 960 5; sleep 1; for a in com.apple.dock; do AXAPP=$a puppet axpress "add desktop" || AXAPP=$a puppet find "desktop"; done; sleep 1; puppet key esc; sleep 1; hand spaces
hand space right; hand spaces; wopen WinE "Epsilon:400,300,600,400" "Epsilon two:700,350,600,400"; hand spaces; hand list
echo "- from desktop 2 to windows of desktop 1 and back"
"$P" --switcher-list | grep -v "no window"
hand cmdtab tab tab cards | tail -40; hand spaces
for t in "tab" "tab tab" "stab" "tab tab tab"; do echo "- $t"; hand cmdtab $t | tail -3; hand spaces; done
hand cmdtab tab e p s i l o n | tail -3; hand spaces; hand cmdtab tab a l p h a | tail -3; hand spaces
wopen WinD "Delta:300,300,700,500" "Delta small:400,350,500,300"; hand put WinD "Delta" AXFullScreen true; sleep 2.5; hand spaces; shot full
hand cmdtab tab shot:sw-over-full | tail -2; hand spaces; echo "- back to the full screen window"; hand cmdtab tab d e l t a | tail -3; hand spaces
echo "- its other window"; hand raise WinA "Alpha one"; sleep 1; hand cmdtab tab d e l t a "sleep:0.2" tab | tail -3; hand spaces
for k in 1 2 3 4; do hand cmdtab quick tab | tail -1; done; hand spaces
hand put WinD "Delta" AXFullScreen false; sleep 2; wquit WinD WinE
section "switcher: no windows, one window, slow app"
osascript -e 'tell application "TextEdit" to close every window saving no' >/dev/null; sleep 0.5; hand raise WinA "Alpha one"
hand cmdtab tab t e x t e d | tail -3; sleep 1; hand list | head -5; shot textedit-none; puppet key esc
wopen WinF; hand raise WinA "Alpha one"; hand cmdtab tab w i n f | tail -3; tail -2 "$OUT/WinF-keys.log"
wopen WinS --slow 0.6 "Slow one:700,500,500,300" "Slow two:760,560,500,300"; hand raise WinA "Alpha one"; for t in 1 2 3; do hand cmdtab tab s l o w | tail -2; sleep 1; hand front; hand raise WinA "Alpha one"; sleep 0.5; done; wquit WinS
section "switcher: another keyboard"
hand input com.apple.keylayout.French; hand raise WinB "Beta one"; hand raise WinA "Alpha one"
echo "- the key that types a, with WinB marked"; hand cmdtab tab key:12 cards | tail -20; sleep 1; pgrep -x WinB >/dev/null && echo "WinB still runs" || echo "WinB was quit"
echo "- the key that types z"; wopen WinB "Beta one:200,300,520,360" "Beta z:900,120,560,380"; hand raise WinA "Alpha one"; hand cmdtab tab key:13 | tail -2; hand list | grep WinB
hand input com.apple.keylayout.US
section "switcher: Q and W held a moment too long"
wquit WinB WinC; for a in WinB WinC WinE WinF; do wopen $a "$a one:300,300,600,400"; done; hand raise WinA "Alpha one"
runs() { local a; for a in WinA WinB WinC WinE WinF; do pgrep -x $a >/dev/null && printf "%s runs, " $a || printf "%s QUIT, " $a; done; echo; }
runs; echo "- Q for 0.3 s"; hand cmdtab tab key:12 esc | tail -2; sleep 1; runs; echo "- Q for 1 s"; hand cmdtab tab long:12,1 esc | tail -2; sleep 1.5; runs
wopen WinD "One:200,200,500,300" "Two:240,240,500,300" "Three:280,280,500,300" "Four:320,320,500,300" "Five:360,360,500,300"; hand raise WinA "Alpha one"; hand list | grep -c WinD; echo "- W for 1 s"; hand cmdtab tab long:13,1 esc | tail -2; sleep 1; hand list | grep -c WinD; hand list | grep -c WinA; wquit WinD WinE; wopen WinB "Beta one:200,300,520,360"; wopen WinC "Gamma one:1000,300,500,400"; wopen WinA "Alpha one:100,100,700,500" "Alpha two:300,150,640,420"; hand raise WinB "Beta one"; hand raise WinA "Alpha one"
section "switcher: many times"
S=$(date +%s); for k in $(seq 1 60); do hand cmdtab quick tab >/dev/null; done; echo "60 taps in $(( $(date +%s)-S )) s"; feel; hand taps Perch; typed WinA
section "switcher: only one window"
wquit WinB WinC WinF; osascript -e 'tell application "Preview" to quit' -e 'tell application "Terminal" to quit' -e 'tell application "TextEdit" to quit' >/dev/null 2>&1; osascript -e 'tell application "Finder" to close every window' >/dev/null; for t in "Alpha two" Twin Twin; do puppet windows WinA >/dev/null; hand raise WinA "$t" && puppet key cmd+w; sleep 0.4; done
hand list; hand cmdtab tab cards; hand cmdtab quick tab; hand cmdtab stab | tail -3; hand state
