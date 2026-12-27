watching() { local i; for i in $(seq 1 "$1"); do echo "  $(date +%T) $(hand arrive key 8) | $(hand arrive move 8) | Perch taps $(hand taps Perch | grep -c ' on ')"; done; }
# words NAME-OF-APP : types abc with real keys and counts what the window got
words() { local a b; a=$(grep -c KEY "$OUT/$1-keys.log"); hand type a b c d e f; sleep 0.6; b=$(grep -c KEY "$OUT/$1-keys.log"); [ $((b-a)) = 6 ] && pass "6 keys arrive ($2)" || fail "$((b-a)) of 6 keys arrive ($2)"; }
clicks() { local a b; a=$(grep -c DOWN "$OUT/$1-keys.log"); puppet click 420 420; puppet click 440 440; sleep 0.4; b=$(grep -c DOWN "$OUT/$1-keys.log"); [ $((b-a)) = 2 ] && pass "2 clicks arrive ($2)" || fail "$((b-a)) of 2 clicks arrive ($2)"; }
takeaway() { tccutil reset Accessibility dev.perch.Perch >/dev/null; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; }
round_trip() { # what
  section "Accessibility taken away: $1"
  hand raise WinB "Beta one"; hand raise WinA "Alpha one"; hand taps Perch; watching 1; words WinA "before"; clicks WinA before
  ( sleep 1.5; tccutil reset Accessibility dev.perch.Perch ) & watching 5; "$P" --swoop-check | head -1; echo "  the permission service starts again"; ( sleep 1; sudo killall tccd; killall tccd ) 2>/dev/null & watching 7; hand raise WinA "Alpha one"; words WinA "without"; clicks WinA without; hand state; hand taps Perch; hand cmdtab tab | tail -3; alive && echo "Perch runs"; shot "without-$1"
  section "Accessibility given back: $1"
  giveback; sleep 9; hand taps Perch; hand raise WinB "Beta one"; hand raise WinA "Alpha one"; watching 2; words WinA "again"; clicks WinA again; hand cmdtab quick tab | tail -1; hand cmdtab tab | tail -3; hand raise WinA "Alpha one"; hand set WinA "Alpha one" 303 207 701 503; hand ring left; echo "ring after: $(hand frame WinA "Alpha one")"; hand hot 5; sleep 1; echo "key for right after: $(hand frame WinA "Alpha one")"; hand state
}
wopen WinA "Alpha one:300,200,700,500" "Alpha two:350,260,640,420"; wopen WinB "Beta one:200,300,520,360"
round_trip usual
section "every tap on"
for k in windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled launcher.enabled; do defaults write $D $k -bool true; done
defaults write $D windows.dragMods -int 4352; restart; sleep 3; hand taps Perch; feel
round_trip everything
section "taken away in the middle"
hand raise WinA "Alpha one"; ( sleep 0.8; takeaway ) & hand cmdtab tab sleep:4 | tail -3; hand state; hand raise WinA "Alpha one"; words WinA "after the switcher lost it"; giveback; sleep 8
hand raise WinA "Alpha one"; ( sleep 0.6; takeaway ) & hand ring aim:90,0 sleep:4; echo "ring: $(hand frame WinA "Alpha one")"; hand state; words WinA "after the ring lost it"; puppet windows Perch; giveback; sleep 8
section "ended in the middle"
hand raise WinA "Alpha one"; ( sleep 0.8; kill -9 $(pid) ) & hand cmdtab tab sleep:1.5 | tail -3; hand state; hand raise WinA "Alpha one"; words WinA "after Perch died in the switcher"; start; sleep 2
hand raise WinA "Alpha one"; ( sleep 0.5; kill -9 $(pid) ) & hand ring aim:90,0 sleep:1.5; hand state; words WinA "after Perch died in the ring"; start; sleep 2
echo "- Perch stands still"; kill -STOP $(pid); S=$(date +%s); watching 4; words WinA "while Perch stands still"; echo "$(( $(date +%s)-S )) s"; kill -CONT $(pid); sleep 2; hand taps Perch; watching 1; hand cmdtab quick tab | tail -1
section "secure input"
hand raise WinB "Beta one"; hand raise WinA "Alpha one"; hand secure 9 & sleep 1; hand state; words WinA "secure input on"; hand cmdtab tab | tail -3; hand raise WinA "Alpha one"; hand set WinA "Alpha one" 303 207 701 503; hand ring left; echo "ring under secure input $(hand frame WinA "Alpha one")"; wait %1 2>/dev/null; sleep 6; hand state; hand raise WinB "Beta one"; hand raise WinA "Alpha one"
hand cmdtab tab | tail -3; hand raise WinA "Alpha one"; hand set WinA "Alpha one" 303 207 701 503; hand ring left; echo "ring after secure input $(hand frame WinA "Alpha one")"; words WinA "after secure input"
echo "- it begins while the switcher is open"; ( sleep 0.8; hand secure 5 >/dev/null ) & hand cmdtab tab sleep:1.5 | tail -2; puppet windows Perch | head; hand state; sleep 5; words WinA "after"; hand raise WinA "Alpha one"
section "many times"
for k in $(seq 1 40); do hand ring left >/dev/null; hand ring right >/dev/null; done; hand state; feel; words WinA "after 80 rings"; crashes
section "window buttons"
for k in snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter dictation.enabled swoop.enabled windows.quitOnClose launcher.enabled; do defaults write $D $k -bool false; done
defaults write $D windows.redHides -bool true; defaults write $D windows.redHidesApps "test.WinB"; defaults write $D windows.redBlocked -bool true; defaults write $D windows.redBlockedApps "test.WinC"; restart; sleep 2
wopen WinC "Gamma one:1100,250,500,400"
btn() { hand raise $1 "$2"; puppet click $(hand button $1 "$2" $3) 1 ${4:-}; sleep 1; }
seen() { hand list | grep -c "$1 "; }
hand set WinA "Alpha one" 303 207 701 503; btn WinA "Alpha one" AXMinimizeButton; echo "yellow: WinA windows on screen $(seen WinA), front $(puppet front), minimized $(hand isset WinA "Alpha one" AXMinimized)"; open -a "$APPS/WinA.app"; sleep 1
btn WinA "Alpha one" AXMinimizeButton opt; echo "option yellow: minimized $(hand isset WinA "Alpha one" AXMinimized) other $(hand isset WinA "Alpha two" AXMinimized)"; hand put WinA "Alpha one" AXMinimized false; sleep 1
btn WinB "Beta one" AXCloseButton; echo "red hides: WinB on screen $(seen WinB), all $(hand list all | grep -c 'WinB "Beta')"; open -a "$APPS/WinB.app"; sleep 1; btn WinC "Gamma one" AXCloseButton; echo "red blocked: WinC on screen $(seen WinC)"
btn WinC "Gamma one" AXCloseButton opt; echo "option red: WinC on screen $(seen WinC)"
hand set WinA "Alpha one" 303 207 701 503; sleep 0.3; G=$(hand frame WinA "Alpha one"); btn WinA "Alpha one" AXFullScreenButton; echo "green: $(hand frame WinA "Alpha one")"; btn WinA "Alpha one" AXFullScreenButton; same "green twice" "$G" "$(hand frame WinA "Alpha one")"
do_ maximize; M=$(hand frame WinA "Alpha one"); btn WinA "Alpha one" AXFullScreenButton; F2=$(hand frame WinA "Alpha one"); echo "green after the tile Maximize: $M then $F2"; [ "$M" = "$F2" ] && fail "green button does nothing on a window the ring made full"; hand isset WinA "Alpha one" AXFullScreen
btn WinA "Alpha one" AXFullScreenButton opt; sleep 1.5; echo "option green: full $(hand isset WinA "Alpha one" AXFullScreen) $(hand frame WinA "Alpha one")"; [ "$(hand isset WinA "Alpha one" AXFullScreen)" = true ] && { hand put WinA "Alpha one" AXFullScreen false; sleep 2; }
section "moving with keys held"
hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; hand mods 600 450 800 550; same "move by 200,100" "503 307 701 503" "$(hand frame WinA "Alpha one")"; hand mods 1100 700 1150 740 shift; echo "size by 50,40 at the bottom right: $(hand frame WinA "Alpha one") wanted 503 307 751 543"; hand set WinA "Alpha one" 303 207 701 503; hand mods 350 260 330 240 shift; echo "size by -20,-20 at the top left: $(hand frame WinA "Alpha one") wanted 283 187 721 523"; hand state
section "dragging to an edge"
defaults write $D windows.modifierDrag -bool false; restart; sleep 1
dragto() { hand set WinA "Alpha one" 303 207 701 503; hand raise WinA "Alpha one"; puppet drag 660 220 $1 $2 0.8 0.5; sleep 1.1; }
hand set WinA "Alpha one" 303 207 701 503; do_ maximize; AREA=$(hand frame WinA "Alpha one")
for v in "1:500:left" "1918:500:right" "900:1:maximize" "1:40:topLeft" "1918:40:topRight" "1:1070:bottomLeft" "1918:1070:bottomRight"; do IFS=: read -r x y a <<< "$v"; dragto $x $y; same "drag to $x,$y $a" "$(want $a "$AREA")" "$(hand frame WinA "Alpha one")"; done
hand set WinA "Alpha one" 303 207 701 503; do_ left; puppet drag 480 45 900 400 0.8; sleep 0.6; echo "dragged away: $(hand frame WinA "Alpha one"), was 701 503"; hand state
section "dock clicks and Quit when the last window closes"
defaults write $D windows.quitOnClose -bool true; defaults write $D showRunning -bool true; defaults write $D windows.dockMinimize -bool true; restart; sleep 2
hand raise WinA "Alpha one"; puppet clickon WinA --role AXButton; sleep 1.2; echo "dock click: minimized $(hand isset WinA "Alpha one" AXMinimized) $(hand isset WinA "Alpha two" AXMinimized)"; puppet clickon WinA --role AXButton; sleep 1.2; echo "again: minimized $(hand isset WinA "Alpha one" AXMinimized) $(hand isset WinA "Alpha two" AXMinimized)"
wopen WinE "Epsilon:300,300,500,400" "Zeta:500,400,500,400"; sleep 2; hand raise WinE Zeta; puppet key cmd+w; sleep 3; pgrep -x WinE >/dev/null && echo "WinE runs with one window left"; hand put WinE Epsilon AXMinimized true; sleep 3; pgrep -x WinE >/dev/null && echo "WinE runs with a minimized window"; hand put WinE Epsilon AXMinimized false; sleep 1; hand raise WinE Epsilon; puppet key cmd+w; sleep 4; pgrep -x WinE >/dev/null && fail "WinE still runs without a window" || pass "WinE quit with its last window"
