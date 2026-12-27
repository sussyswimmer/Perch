where() { echo "$(hand spaces | tail -1), $(hand front)"; }
# reach WHAT APP TITLE steps... : the switcher with these keys; is that window in front, with the keys, on the desktop in view?
judge() { local f="$(hand front)" a t i j r; IFS='|' read -r a t i j r <<< "$f"; if [ "$a" = "$2" ] && [ "$t" = "$3" ] && [ "$i" = "$j" ]; then pass "$1: $(where)"; else fail "$1: wanted $2 $3, $(where)"; fi; }
reach() { local w="$1" a="$2" t="$3"; shift 3; hand cmdtab tab "$@" | grep marked | tail -1; sleep 2.2; judge "$w" "$a" "$t"; }
desk() { hand space left; hand space left; hand space left; [ "$1" = 2 ] && hand space right; [ "$1" = 3 ] && { hand space right; hand space right; }; sleep 0.4; }
section "switcher: one app with windows on two desktops"
wopen WinA "Marble:100,100,700,500"; wopen WinB "Beta:200,300,520,360"; M=$(hand id WinA Marble)
open -a "Mission Control"; sleep 2; puppet move 960 5; sleep 1; AXAPP=com.apple.dock puppet axpress "add desktop"; sleep 1; puppet key esc; sleep 1; puppet move 960 700
hand space right; wopen WinC "Gamma:1000,300,500,400"; pkill -USR1 -x WinA; sleep 1; hand spaces; hand list; "$P" --switcher-list | grep "^w"
for r in 1 2; do
  desk 2; hand raise WinC Gamma; reach "from another app to the app's window on the other desktop" WinA Marble m a r b l e
  desk 2; hand raise WinA Coral; reach "from the app's window here to the one there" WinA Marble m a r b l e
  desk 1; hand raise WinA Marble; reach "the same from desktop 1 to 2" WinA Coral c o r a l
  desk 1; hand raise WinB Beta; reach "from another app on desktop 1 to 2" WinA Coral c o r a l
done
desk 2; hand raise WinA Coral; "$P" --switcher-go "$M"; sleep 1; where
desk 2; hand raise WinA Coral; hand menu WinA Marble; sleep 2; judge "for comparison, the Window menu of macOS" WinA Marble
section "switcher: full screen"
desk 1; wopen WinD "Delta:300,300,700,500" "Small:400,350,500,300"; hand put WinD Delta AXFullScreen true; sleep 3; where
for r in 1 2; do
  reach "to the full screen window" WinD Delta d e l t a
  reach "from full screen to the app's other window" WinD Small s m a l l
  reach "to the full screen window again" WinD Delta d e l t a
  reach "from full screen to another app" WinB Beta b e t a
  reach "back to full screen" WinD Delta d e l t a
  hand cmdtab quick tab | tail -1; sleep 2; echo "quick tap from full screen: $(where)"; hand cmdtab quick tab | tail -1; sleep 2; echo "and once more: $(where)"
done
reach "to full screen" WinD Delta d e l t a; hand menu WinD Small; sleep 2; judge "for comparison, the Window menu of macOS from full screen" WinD Small
reach "to full screen" WinD Delta d e l t a; hand put WinD Delta AXFullScreen false; sleep 2; wquit WinD
mkdir -p ~/docs; echo red > ~/docs/red.txt; echo blue > ~/docs/blue.txt; desk 1; open -a TextEdit ~/docs/red.txt ~/docs/blue.txt; sleep 2; hand put TextEdit red.txt AXFullScreen true; sleep 3; where
reach "TextEdit: to full screen" TextEdit red.txt r e d; reach "TextEdit: from full screen to its other window" TextEdit blue.txt b l u e; reach "TextEdit: to full screen" TextEdit red.txt r e d; hand menu TextEdit blue.txt; sleep 2; judge "for comparison, TextEdit's Window menu" TextEdit blue.txt
reach "TextEdit: to full screen" TextEdit red.txt r e d; hand put TextEdit red.txt AXFullScreen false; sleep 2
section "switcher: a hidden app"
desk 1; hand raise WinB Beta; do_ hide 1; hand list | grep -c WinB; where; reach "a hidden app" WinB Beta b e t a
section "a click on TextEdit in the dock"
defaults write $D showRunning -bool true; defaults write $D windows.dockMinimize -bool true; restart; closewin; hand raise TextEdit red.txt
st() { local w; for w in red.txt blue.txt; do echo "    $w $(hand attr TextEdit $w AXMinimized AXSubrole)"; done; }
for c in first second; do puppet clickon TextEdit --role AXButton >/dev/null; sleep 1.6; echo "  $c click"; st; done
defaults write $D windows.dockMinimize -bool false; osascript -e 'tell application "TextEdit" to quit' >/dev/null 2>&1
section "Q and W held, with macOS's own switcher and with Perch's"
runs() { local a; for a in WinB WinC WinE WinF; do pgrep -x $a >/dev/null && printf "%s runs, " $a || printf "%s QUIT, " $a; done; echo; }
for on in false true true; do defaults write $D switcher -bool $on; restart; closewin; wquit WinB WinC WinE WinF WinG; for a in WinB WinC WinE WinF WinG; do wopen $a "$a one:300,300,600,400"; done; hand cmdtab tab long:12,1 esc >/dev/null; sleep 1.5; echo "Perch's switcher $on, Q for 1 s: $(runs)"; done
wquit WinB WinC WinE WinF WinG; wopen WinF "One:200,200,500,300" "Two:240,240,500,300" "Three:280,280,500,300" "Four:320,320,500,300"; hand cmdtab tab long:13,1 esc >/dev/null; sleep 1; echo "W for 1 s: $(hand list | grep -c WinF) of 4 windows left"; wquit WinF
section "French keyboard once more"
wquit WinA; for a in WinB WinC; do wopen $a "$a one:300,300,600,400" "$a two:400,340,600,400"; done; hand input com.apple.keylayout.French
hand cmdtab stab key:12 cards | tail -6; sleep 1; echo "the key of A: $(runs)"; hand list | grep Win; hand input com.apple.keylayout.US; wquit WinB WinC
section "tiles: bottom right on another key, left on Q"
for i in "${!ACT[@]}"; do [ "${ACT[$i]}" = bottomRight ] && KEY[$i]=40; [ "${ACT[$i]}" = left ] && KEY[$i]=12; done; tilekeys; restart; closewin; wopen WinA "Marble:300,200,700,500"
hand raise WinA Marble; do_ bottomRight; same "bottom right on K" "960 516 960 485" "$(fr WinA Marble)"; hand set WinA Marble 303 207 701 503; do_ left; echo "left on Q: $(fr WinA Marble)"
section "signs of the US keyboard with Right Option"
for k in - "[" = c 2 e; do for s in 0.05 0.25; do hand set WinA Marble 303 207 701 503; hand raise WinA Marble; a=$(grep -c KEY "$OUT/WinA-keys.log"); hand opt $s "$k"; b=$(grep -c KEY "$OUT/WinA-keys.log"); echo "option $k after $s s: $((b-a)) typed $([ $b -gt $a ] && grep KEY "$OUT/WinA-keys.log" | tail -1 | cut -d' ' -f3-4), window $(fr WinA Marble)"; done; done; wquit WinA
