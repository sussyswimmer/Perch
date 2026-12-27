S=~/Stuff; rm -rf "$S"; mkdir -p "$S"/{F1,F19,docs,Desk}; echo one > "$S/F1/one.txt"; for i in $(seq 1 19); do echo $i > "$S/F19/note $i.txt"; done; for i in 1 2 3 4 5 6 7 8 9; do echo "document $i" > "$S/docs/doc$i.txt"; echo $i > "$S/Desk/file$i.txt"; done
bar() { python3 $Z/dockax.py list | head -1 | cut -c1-150; }
section "keys that switch Spaces"
put two; start; closewin; idle; echo "Space keys: $(defaults read $D spaceKeys 2>&1 | tail -1)"; bar
note "arrow keys as my first tool sends them"; puppet key ctrl+cmd+right; sleep 1; bar
note "with the flags of a real arrow key"; for k in right right right left; do dk arrow $k ctrl cmd; sleep 1; echo "$k: $(bar)"; done
note "sent by System Events"; guard 15 osascript -e 'tell application "System Events" to key code 124 using {control down, command down}'; sleep 1; bar
note "by the numbers above the bar, the pointer coming from the Trash"; chip() { puppet move $(tp ^trash) 2>/dev/null || puppet move $(edge); sleep 0.7; local c; c=$(at "Space $1"); echo "chip $1 at $c"; tap "$c"; sleep 1; bar; }; chip 2; chip 3; chip 1
section "a group: its name, an app let go on the bar"
for i in 1 2; do put ui; start; closewin; idle; puppet click $(grp); sleep 1.2; M=$(inpanel Maps); echo "Maps at $M"; dk path 0.8 $M $(tp ^Calculator$); sleep 1.2; lay | tail -1; shot group-bar-$i; puppet key esc; sleep 0.8; done
puppet click $(grp); sleep 1.2; TF=$(puppet center "Maps, Mail" --role AXTextField); echo "name at $TF"; if tap "$TF"; then sleep 0.4; puppet key cmd+a; puppet type "Travel"; puppet key return; sleep 0.8; shot renamed; fi; puppet key esc; sleep 0.8; lay | tail -1
section "a display goes while its folder is open, auto-hide on"
defaults write $D autohide -bool true
far() { local i c; for i in 0 1 2; do c=$(tp ^F19$ $i 2>/dev/null); [ -n "$c" ] && [ "${c% *}" -gt 1920 ] && echo $c && return; done; }
state() { puppet windows Perch | grep "layer 20 \|layer 19 " | sed "s/^/  $1: /"; }
for open in no yes yes; do put two; bin/vdisplay 1440 900 & V=$!; sleep 4; dk place right; sleep 2; start; closewin; puppet move 2640 899; sleep 1.5; X=$(far); note "folder open: $open, tile at $X"
  [ $open = yes ] && { puppet click $X; sleep 1.5; }; state "before"; kill $V; sleep 4; puppet move 900 500; sleep 3; state "3 s after"; puppet move 960 1079; sleep 1.2; state "pointer at the foot"; puppet move 900 500; sleep 12; state "12 s away"; done; shot stays
note "another folder opened and closed"; tap "$(tp ^F19$)"; sleep 1.5; puppet key esc; sleep 1; puppet move 900 500; sleep 4; state "after"; 
note "unplugged, stepping through the Spaces, plugged in"; defaults write $D autohide -bool false; put two; bin/vdisplay 1440 900 & V=$!; sleep 4; dk place right; sleep 2; start; closewin; idle; lay; kill $V; sleep 4; chip 2; chip 3; sleep 1; lay; bin/vdisplay 1440 900 & V=$!; sleep 5; lay; tiles; kill $V; sleep 3
section "a display below, dock hidden"
put two; defaults write $D autohide -bool true; bin/vdisplay 1440 900 & V=$!; sleep 4; dk place below; sleep 3; start; closewin; puppet move 960 500; sleep 2.5; state "hidden"
guard 15 osascript -e "tell application \"Finder\"
activate
close every window
open POSIX file \"$S/Desk\"
set bounds of front window to {400, 1090, 1400, 1700}
end tell"; sleep 2; AXAPP=Finder puppet windows Finder | head -3; screencapture -x -D2 "$OUT/907-below.png"
for y in 1090 1104 1112 1130 1170 1210 1230 1240 1260; do dk hits $y 450 1350; done
note "right clicks in that window: beside the hidden dock, on it, below it"; for p in "600 1200" "960 1120" "960 1170" "960 1225" "960 1300"; do puppet rclick $p; sleep 0.7; echo "$p: $(dk items | cut -c1-90)"; puppet key esc; sleep 0.4; done
kill $V; sleep 2; defaults write $D autohide -bool false
section "previews on small displays"
put text; start; closewin; open -a TextEdit "$S"/docs/doc[123].txt; sleep 4; puppet windows TextEdit | head -4; P=$(tp ^TextEdit$); idle; puppet move $P; sleep 2.5; shot preview3; T=$(puppet center "doc1.txt" --n 0); echo "doc1 at $T"; puppet find "doc1" | head -4
note "does the preview come each time"; hov() { idle; sleep 1; puppet move $P; sleep 2.2; echo "$1, front $(puppet front): previews $(puppet windows Perch | grep -c 'layer 21 '), pointer on: $(puppet at $P | head -1 | cut -c1-70)"; }
for i in 1 2 3 4; do hov "TextEdit in front $i"; done; shot hover-front; open -a Finder; sleep 1; for i in 1 2 3 4; do hov "Finder in front $i"; done; shot hover-finder
idle; sleep 1; puppet move $P; sleep 2.2
note "a click on a picture"; B=$(python3 $Z/dockax.py panel "doc1.txt"); echo "doc1 in the preview: $B"; [ -n "$B" ] && { puppet move $B; sleep 0.4; puppet click $B; sleep 1.2; puppet windows TextEdit | head -2; }
open -a TextEdit "$S"/docs/*.txt; sleep 4; for mode in "1680 1050" "1440 900" "1280 800" "1280 720" "1024 768"; do idle; puppet mode $mode >/dev/null 2>&1 || { echo "$mode: no such mode"; continue; }; sleep 3; puppet move 500 200; sleep 0.8; P=$(tp ^TextEdit$); echo "$mode: TextEdit at $P"; puppet move $P; sleep 3; puppet windows Perch | grep "layer 21"; shot preview9-${mode% *}; done; puppet mode 1920 1080; sleep 3; pkill -x TextEdit
section "36 apps, each size"
for s in 36 52 96; do defaults write $D iconSize -float $s; put many1; start; closewin; idle; echo "size $s: $(puppet windows Perch | grep 'layer 20')"; shot many-$s 0 900 1920 180; P=$(tp ^Photos$); [ -n "$P" ] && puppet move $P; sleep 1; shot many-$s-hover 0 860 1920 220; done; defaults delete $D iconSize
puppet mode 1024 768; sleep 2; put many1; start; closewin; puppet move 500 300; sleep 1; puppet windows Perch | grep "layer 20"; shot many-1024; puppet mode 1920 1080; sleep 2
