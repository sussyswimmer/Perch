section "files"
S=~/Stuff; rm -rf "$S"; mkdir -p "$S"/{F0,F1,F19,F300,Desk,Gone}; echo one > "$S/F1/one.txt"
for i in $(seq 1 19); do echo $i > "$S/F19/note $i.txt"; done; for i in $(seq -w 1 340); do echo $i > "$S/F300/page $i.txt"; done
for f in alpha beta gamma delta; do echo $f > "$S/Desk/$f.txt"; done; rmdir "$S/Gone"
osacompile -o "$S/Desk/Dummy.app" -e 'delay 1' && cp -R "$S/Desk/Dummy.app" /Applications/Dummy.app
mkdir -p "$S/www"; (cd "$S/www" && exec python3 -m http.server 8123 --bind 127.0.0.1) > "$OUT/web.log" 2>&1 & WEB=$!
finder() { osascript -e "tell application \"Finder\"
activate
close every window
open POSIX file \"$1\"
set bounds of front window to {60, 120, 760, 560}
set current view of front window to icon view
end tell" >/dev/null 2>&1; sleep 1.5; }
fat() { AXAPP=Finder puppet center "$1" --exact 2>/dev/null | head -1; }
idle() { puppet move 1500 500; sleep 0.5; }
put ui; start; closewin; idle; tiles; shot bar; lay
section "the bar's menu, Edit Dock"
E1=$(edge); echo "bar edge at $E1"; mi "$E1"; mi "$(at Notes)"; mi "$(at Downloads)"; mi "$(at Spacer)"
m "$E1" "Edit Dock"; shot edit; puppet find "Remove " | cut -c1-90; echo "badges: $(puppet count "Remove ")"
puppet axpress "Remove Battery"; sleep 0.8; lay
puppet clickon "Remove Spacer"; sleep 0.8; lay
P1=$(at Notes); P2=$(at Chess); echo "Notes $P1 Chess $P2"; dk path 0.5 $P1 $(( ${P2% *} + 30 )) ${P2#* }; sleep 0.8; lay; shot moved
puppet find "Done"; puppet clickon "Done" || m "$E1" "Done Editing"; sleep 0.5; idle; shot edited; echo "badges after: $(puppet count "Remove ")"
section "dragging without Edit Dock"
P1=$(at Calculator); dk path 0.5 $P1 $(( ${P1% *} + 125 )) ${P1#* }; sleep 0.8; lay
P1=$(at Calculator); dk path 0.5 $P1 $(( ${P1% *} + 10 )) 700; sleep 0.8; lay; shot dragged-off
section "sizes, move, remove, spacer, new group"
C=$(python3 $Z/ui.py grep ":" | grep "\[" | head -3); E1=$(edge)
puppet ax $D 8 | grep -n "AXStaticText" | head -5; T="$(( $(at Notes | cut -d' ' -f1) + 130 )) $(at Notes | cut -d' ' -f2)"; mi "$T"
m "$T" "Wide"; lay; shot wide; m "$T" "Compact"; lay
m "$E1" "Add Spacer"; lay; X=$(at Spacer); [ -n "$X" ] && { mi "$X"; m "$X" "With a Line"; m "$(at Spacer)" "Wide"; shot spacer; lay; m "$(at Spacer)" "Remove Spacer"; lay; }
mi "$(at Notes)"; m "$(at Notes)" "Move Right"; lay; m "$(at Notes)" "Move to Group" "New Group"; lay; idle; shot newgroup
section "link by the menu"
m "$(edge)" "Add Link"; sleep 0.6; shot addlink; puppet windows Perch; puppet type "localhost:8123/two"; puppet key return; sleep 1; lay; [ -n "$(puppet windows Perch | grep 'layer 8 ')" ] && puppet key esc
for bad in "file:///etc/hosts" "not a link" ""; do m "$(edge)" "Add Link"; sleep 0.6; puppet type "$bad"; puppet key return; sleep 0.8; shot link-bad; puppet key esc; sleep 0.4; done; lay
section "the group"
G="Group"; puppet find "apps" | head; GP=$(puppet center ", 3 apps"); puppet click $GP; sleep 1; shot group; tiles 60 | tail -20
puppet find "Group name" | head -3; TF=$(puppet center "" --role AXTextField); echo "field $TF"; puppet click $TF; sleep 0.3; puppet key cmd+a; puppet type "Travel & Post"; puppet key return; sleep 0.7; shot renamed; puppet key esc; sleep 0.8; lay
puppet click $GP; sleep 1; M=$(at Maps); echo "Maps in the panel at $M"; mi "$M"
note "an app of the group let go on the bar"; dk path 0.6 $M ${M% *} $(( ${M#* } - 5 )) $(edge); sleep 1; lay; shot group-drop-bar; puppet key esc; sleep 0.8
puppet click $GP; sleep 1; M=$(at Maps); note "let go on the empty desktop"; dk path 0.6 $M 1700 200; sleep 1; lay; puppet key esc; sleep 0.8
GP=$(puppet center "apps" --n 0); puppet click $GP; sleep 1; note "Move Back to the Dock"; m "$(at Music)" "Move Back"; lay; puppet key esc; sleep 0.8; idle; shot group-after
section "Finder to the group, the bar, the trash, the shelf"
finder "$S/Desk"; shot finder; AXAPP=Finder puppet find "Dummy" | head -3; puppet center "beta.txt" 2>/dev/null; echo "alpha at $(fat alpha.txt), Dummy at $(fat Dummy.app) $(fat Dummy)"
DA=$(fat Dummy.app); [ -n "$DA" ] || DA=$(fat Dummy); GP=$(puppet center "apps" --n 0); note "app to the group"; dk path 0.8 $DA $GP; sleep 1; lay
note "app to the bar"; dk path 0.8 $DA $(edge); sleep 1; lay; note "again"; dk path 0.8 $DA $(edge); sleep 1; lay
note "file to the bar"; dk path 0.8 $(fat beta.txt) $(edge); sleep 1; lay; defaults read $D shelf
note "file to the shelf tile"; SH=$(at Shelf); [ -n "$SH" ] || SH=$(puppet center "shelf"); echo "shelf $SH"; dk path 0.8 $(fat gamma.txt) $SH; sleep 1; defaults read $D shelf; idle; shot shelf
puppet click $SH; sleep 0.8; shot shelf-open; tiles 50 | tail; puppet key esc; idle; rm "$S/Desk/gamma.txt"; puppet click $SH; sleep 0.8; shot shelf-gone; puppet key esc; idle
note "folder to the bar"; mkdir -p "$S/Desk/Trip"; sleep 2; dk path 0.8 $(fat Trip) $(edge); sleep 1; lay
note "file to the trash"; osascript -e 'tell application "Finder" to empty trash' >/dev/null 2>&1; restart; closewin; finder "$S/Desk"; TR=$(at trash); echo "trash $TR"; idle; shot trash-empty $(( ${TR% *} - 60 )) $(( ${TR#* } - 40 )) 120 80
dk path 0.8 $(fat alpha.txt) $TR; sleep 1.5; idle; ls -a ~/.Trash; shot trash-full $(( ${TR% *} - 60 )) $(( ${TR#* } - 40 )) 120 80
m "$TR" "Empty Trash"; sleep 0.8; shot empty-ask; puppet windows | grep -v "layer 2" | head; puppet key return; sleep 3; shot empty-after; ls -a ~/.Trash; idle; shot trash-emptied $(( ${TR% *} - 60 )) $(( ${TR#* } - 40 )) 120 80
note "trashed and emptied in Finder"; osascript -e "tell application \"Finder\" to delete POSIX file \"$S/Desk/delta.txt\"" >/dev/null; sleep 3; idle; ls ~/.Trash; shot trash-by-finder $(( ${TR% *} - 60 )) $(( ${TR#* } - 40 )) 120 80
puppet move 1000 1010; sleep 1; idle; sleep 5; shot trash-later $(( ${TR% *} - 60 )) $(( ${TR#* } - 40 )) 120 80
section "an app of a group let go on the trash"
quit; python3 - "$F" <<'P'
import json,sys
d=json.load(open(sys.argv[1]))
for t in d["spaces"][0]["tiles"]:
    if t["kind"]=="appGroup" and len(t.get("paths") or [])>0: t["paths"]=["/Applications/Dummy.app","/System/Applications/Chess.app"]; break
json.dump(d,open(sys.argv[1],"w"))
P
start; closewin; lay; GP=$(puppet center ", 2 apps"); puppet click $GP; sleep 1; M=$(at Dummy); TR=$(at trash); echo "Dummy $M trash $TR"; ls -d /Applications/Dummy.app; dk path 0.8 $M 1500 700 $TR; sleep 2; shot app-on-trash; ls -d /Applications/Dummy.app; ls ~/.Trash; lay; puppet key esc
