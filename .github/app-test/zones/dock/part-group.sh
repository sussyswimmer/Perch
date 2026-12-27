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
corner() { shot "$1" $(add "$TR" -60 -40) 120 80; }
put ui; start; closewin; idle; tiles; shot bar; lay
section "the bar's menu, Edit Dock"
mi "$(edge)"; mi "$(tp ^Notes$)"; mi "$(tp ^Spacer)"; mi "$(grp)"; mi "$(tp ^F19$)"; mi "$(tp '^Link')"; mi "$(tp ^trash)"
m "$(edge)" "Edit Dock"; shot edit; echo "badges: $(puppet count "Remove ")"; puppet axpress "Remove Battery"; sleep 0.8; lay; tiles
note "Calculator dragged behind Chess in Edit Dock"; drag 0.6 "$(tp ^Calculator$)" "$(add "$(tp ^Chess$)" 30)"; lay; shot moved
note "Escape or Done"; puppet clickon "Done" --exact; sleep 0.6; idle; echo "badges after: $(puppet count "Remove ")"
section "dragging without Edit Dock"
drag 0.6 "$(tp ^Calculator$)" "$(add "$(tp ^Notes$)" -30)"; lay; note "Notes far off the bar"; drag 0.6 "$(tp ^Notes$)" "1500 400"; lay; shot dragged-off
section "sizes, move, remove, spacer, new group"
SP=$(tp ^Spacer); GP=$(grp); T="$(( (${SP% *} + ${GP% *} - 26) / 2 )) ${GP#* }"; echo "clock at $T"; mi "$T"; m "$T" "Wide"; lay; shot wide; m "$T" "Compact"; lay
m "$(edge)" "Add Spacer"; lay; mi "$(tp ^Chess$)"; m "$(tp ^Chess$)" "Move Right"; lay; m "$(tp ^Chess$)" "Move Left"; m "$(tp ^Chess$)" "Remove from"; lay
section "links by the menu"
m "$(edge)" "Add Link"; puppet type "localhost:8123/two"; puppet key return; sleep 1; lay
for bad in "file:///etc/hosts" "not a link" "" "example.com"; do m "$(edge)" "Add Link"; echo "typed: $bad"; puppet type "$bad"; puppet key return; sleep 0.8; shot link; puppet windows Perch | grep "layer 8 "; puppet key esc; sleep 0.4; done; lay
section "the group"
puppet click $(grp); sleep 1; shot group; tiles; puppet find "" --role AXTextField | head -4; TF=$(puppet center "" --role AXTextField); echo "field $TF"
if [ -n "$TF" ]; then puppet click $TF; sleep 0.3; puppet key cmd+a; puppet type "Travel & Post"; puppet key return; sleep 0.7; shot renamed; fi; puppet key esc; sleep 0.8; lay
puppet click $(grp); sleep 1; M=$(inpanel Maps); echo "Maps in the panel at $M"; mi "$M"; puppet key esc; sleep 0.8
puppet click $(grp); sleep 1; M=$(inpanel Maps); note "an app of the group let go on the bar"; drag 0.8 "$M" "$(tp ^Calculator$)"; lay; shot group-to-bar; puppet key esc; sleep 0.8
puppet click $(grp); sleep 1; M=$(inpanel Maps); note "again, slower, at the bar's left end"; [ -n "$M" ] && dk path 1.6 $M $(add "$M" 40 60) $(edge); sleep 1; lay; puppet key esc; sleep 0.8
puppet click $(grp); sleep 1; M=$(inpanel Maps); note "let go on the empty desktop"; drag 0.8 "$M" "1700 200"; lay; puppet key esc; sleep 0.8
puppet click $(grp); sleep 1; note "Move Back to the Dock"; m "$(inpanel Music)" "Move Back"; lay; puppet key esc; sleep 0.8; idle; shot group-after
note "an app of the group, let go on the bar's own Trash, is in run 52088146818"
note "a widget from the library"; m "$(edge)" "Add Widgets"; sleep 1.2; puppet axpress "Add CPU, compact" --exact; sleep 0.8; lay; closewin; idle
