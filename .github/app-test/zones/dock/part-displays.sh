section "Spaces"
S=~/Stuff; mkdir -p $S/F19; for i in $(seq 1 19); do echo $i > "$S/F19/note $i.txt"; done
sp() { python3 $Z/l.py | head -1; }
put two; start; closewin; puppet move 1500 500; sleep 0.5; P=$(at Calculator); puppet move $P; sleep 1; shot switcher; tiles 20
SW=$(at "Space 2"); echo "chip 2 at $SW"; puppet move $P; sleep 0.5; puppet click $SW; sleep 1; sp; shot space2; for k in ctrl+cmd+right ctrl+cmd+right ctrl+cmd+right ctrl+cmd+left; do puppet key $k; sleep 0.8; echo "$k: $(sp)"; done
note "New, Duplicate, Delete"; puppet move $(edge); sleep 0.5; AD=$(at "Add a Space"); echo "plus at $AD"; puppet click $AD; sleep 0.6; dk items; dk menu "New Space"; sleep 1; lay; shot newspace
puppet move 960 1040; sleep 0.6; m "$(at "Space 2")" "Duplicate Space"; lay
puppet move 960 1040; sleep 0.6; m "$(at "Space 2")" "Delete Space 2"; sleep 0.8; shot delete-ask; puppet key return; sleep 1; lay
puppet move 960 1040; sleep 0.6; m "$(at "Space 1")" "Delete Space 1"; sleep 0.6; puppet key esc; sleep 0.6; echo "after Cancel"; lay
note "the last Space"; put mine; python3 -c "
import json;p='$F';d=json.load(open(p));d['spaces']=d['spaces'][:1];json.dump(d,open(p,'w'))"; start; closewin; puppet move $(edge); sleep 0.8; mi "$(at "Space 1")"; pane "$SPACES"; shot spaces-pane; puppet find Button --role AXButton >/dev/null; puppet axpress "New" --exact; sleep 0.6; sp; closewin
section "a second display"
put two; start; closewin; bin/vdisplay 1440 900 & V=$!; sleep 4; dk place right; sleep 3; puppet screens; puppet windows Perch; lay; screencapture -x -D2 "$OUT/900-second.png"; tiles 60
note "Spaces traded"; m "2640 885" "Show Another Space Here" "Space 1"; sleep 1; lay; sp; screencapture -x -D2 "$OUT/901-traded.png"; shot traded-main
note "Add Widget on the second display"; m "2640 885" "Add Widget" "" >/dev/null; puppet rclick 2640 885; sleep 0.6; dk items; dk menu "Add Widget" "Time" || puppet key esc esc; sleep 0.5; dk items; puppet key esc esc esc; sleep 0.5
note "an app and a folder on the second display"; X=$(puppet center F19 --n 1); [ -n "$X" ] || X=$(puppet center F19); echo "folders: $(puppet find F19 | sed 's/.*\[/[/')"; for i in 0 1; do c=$(puppet center F19 --n $i 2>/dev/null); [ -n "$c" ] && [ "${c% *}" -gt 1920 ] && X=$c; done; puppet click $X; sleep 1.3; screencapture -x -D2 "$OUT/902-folder-second.png"; puppet windows Perch
note "unplugged while its folder is open"; kill $V; for i in 1 2 3 4; do sleep 1.5; echo "-- $i"; puppet windows Perch; done; shot unplugged; puppet screens; puppet click 1700 300; sleep 0.8; puppet windows Perch; shot unplugged-click; puppet key esc; sleep 0.8; puppet windows Perch; lay
P=$(at Calculator); puppet click $P; sleep 2; echo "Calculator opens: $(pgrep -x Calculator | wc -l)"; osascript -e 'quit app "Calculator"'
note "plugged in again"; bin/vdisplay 1440 900 & V=$!; sleep 5; lay; sp; screencapture -x -D2 "$OUT/903-again.png"; puppet windows Perch
note "unplugged, two steps through the Spaces, plugged in"; lay; kill $V; sleep 4; puppet key ctrl+cmd+right; sleep 0.8; puppet key ctrl+cmd+right; sleep 0.8; lay; bin/vdisplay 1440 900 & V=$!; sleep 5; lay
note "unplugged with auto-hide and an open folder"; for i in 0 1; do c=$(puppet center F19 --n $i 2>/dev/null); [ -n "$c" ] && [ "${c% *}" -gt 1920 ] && X=$c; done; defaults write $D autohide -bool true; quit; start; closewin; sleep 1; puppet move ${X% *} 899; sleep 1; puppet click $X; sleep 1.2; puppet windows Perch; kill $V; sleep 4; puppet move 900 500; sleep 2; puppet windows Perch; shot hide-after-unplug; puppet move 960 1079; sleep 1; puppet move 900 500; sleep 2; echo "-- should be hidden"; puppet windows Perch; defaults write $D autohide -bool false
section "a wide Space on a smaller display"
put many; start; closewin; bin/vdisplay 1440 900 & V=$!; sleep 4; dk place right; sleep 3; lay; puppet windows Perch; screencapture -x -D2 "$OUT/904-many.png"; note "the same Space on the main display"; puppet key ctrl+cmd+right; sleep 1.5; lay; puppet windows Perch; shot many-main
kill $V; sleep 3; put wide; bin/vdisplay 1440 900 & V=$!; sleep 3; dk place right; sleep 1; start; closewin; sleep 1; lay; puppet windows Perch; screencapture -x -D2 "$OUT/905-wide2.png"; shot wide-main; puppet key ctrl+cmd+right; sleep 1.5; shot wide-main2
section "a display below, dock hidden"
put two; defaults write $D autohide -bool true; start; closewin; dk place below; sleep 3; puppet screens; puppet move 960 500; sleep 2; puppet windows Perch
W2=$(python3 - <<'P'
import subprocess,re
print(subprocess.run(["puppet","screens"],capture_output=True,text=True).stdout)
P
); open -a TextEdit; sleep 2; osascript -e 'tell application "TextEdit"
activate
make new document
set bounds of front window to {400, 1082, 1400, 1500}
end tell'; sleep 1.5; screencapture -x -D2 "$OUT/906-below.png"; AXAPP=TextEdit puppet find "" --role AXWindow
for y in 1084 1092 1100 1120 1150 1170; do echo "y $y: $(puppet at 960 $y | cut -c1-110)"; done
note "a real click on the title bar buttons at the top"; AXAPP=TextEdit puppet find "" --role AXButton | head -4; B=$(AXAPP=TextEdit puppet center "" --role AXButton --n 1); osascript -e 'tell application "TextEdit" to get bounds of front window'; for y in 1090 1100 1120; do puppet drag 900 $y 960 $((y+60)) 0.6 0.2; sleep 0.8; echo "dragged at $y: $(osascript -e 'tell application "TextEdit" to get bounds of front window')"; osascript -e 'tell application "TextEdit" to set bounds of front window to {400, 1082, 1400, 1500}'; sleep 0.5; done
kill $V; sleep 2; osascript -e 'quit app "TextEdit" saving no'; defaults write $D autohide -bool false
