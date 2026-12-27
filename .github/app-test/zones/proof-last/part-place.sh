# Temporary: the dictation bubble and the box of Swoop stand over the dock, on every display.
section "the bubble and the box over the dock"
cp "$SUP/shortcuts.json" "$W/shortcuts.kept" 2>/dev/null; echo '[{"id":"tmax","combo":{"code":46,"mods":6912},"action":{"kind":"feature","value":"tile.maximize"}}]' > "$SUP/shortcuts.json"; defaults write $D shortcuts.enabled -bool true
bin/vdisplay 1440 900 > "$OUT/vdisplay.txt" 2>&1 & VD=$!; sleep 4; puppet screens
restart; closewin; doc; BX=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); var s=$.NSScreen.screens, o="none"; if (s.count>1) { var a=s.objectAtIndex(0).frame, b=s.objectAtIndex(1).frame; o=(b.origin.x+b.size.width/2)+" "+(a.size.height-b.origin.y-b.size.height) } o'); read -r SX SY <<< "$BX"; echo "the middle of the second display is at $SX, its top at $SY"
two() { guard 10 screencapture -x "$OUT/$1-main.png" "$OUT/$1-second.png"; echo "pictures $1"; }
# stands LABEL bubble|box HOW-MANY : read from the places of the windows
stands() { local p n bad; p=$(python3 "$Z/place.py" "$2"); echo "$p" | sed 's/^/    /'; n=$(echo "$p" | grep -c '^D'); bad=$(echo "$p" | awk '/^D/ && ($11<18 || $11>60)' | wc -l | tr -d ' '); judge "$1" "$(is "$n" "$3")" 1 "$(is "$bad" 0)" "on $n displays with a dock, the space between it and the icons: $(echo "$p" | awk '/^D/ {printf "%s ", $11}')"; }
bubble() { T=$(now); kit mod 54 100010 0.12; waitev "$T" 3 "pill Listening" || echo "  THE BUBBLE DID NOT COME"; sleep 0.8; }
line() { local i; puppet move "$1" "$2"; sleep "${3:-0.5}"; puppet key ctrl+opt+s; for i in 1 2 3 4 5 6 7 8; do sleep 0.2; hand box 2>/dev/null | grep -q "a line to write in" && return 0; done; echo "  the line of Swoop did not open"; return 1; }
bubble; stands "the bubble on two displays" bubble 2; two place-bubble; puppet key esc; sleep 0.8
line 960 500; stands "the box of Swoop on the main display" box 1; two place-box-1; puppet key esc; sleep 0.5; line "$SX" $((SY+400)); stands "the box of Swoop on the second display" box 1; two place-box-2; puppet key esc; sleep 0.5
puppet key ctrl+opt+shift+cmd+m; sleep 1; FR=$(hand frame TextEdit); FOOT=$(echo "$FR" | awk '{print $(NF-2)+$NF}'); echo "  tiled with the dock up: $FR"; UP=$FOOT

section "the same with large icons"
quit; defaults write $D iconSize -float 92; start; closewin; open -a TextEdit; sleep 1; bubble; stands "the bubble with large icons" bubble 2; two place-large; puppet key esc; sleep 0.8; line "$SX" $((SY+400)); stands "the box with large icons, second display" box 1; puppet key esc; sleep 0.5; quit; defaults delete $D iconSize

section "a dock that hides by itself"
defaults write $D autohide -bool true; start; closewin; open -a TextEdit; sleep 1; puppet move 960 500; sleep 2.5; puppet windows Perch | grep "layer 20 " | head -4
bubble; F1=$(since "$T" | grep " frames " | tail -1 | grep -oE '25#[0-9]+:[-0-9,]+520x80' | tr '\n' ' '); two place-hidden; puppet move 960 1079; sleep 1.4; F2=$(puppet windows Perch | grep "520x80" | tr '\n' ' '); python3 "$Z/place.py" bubble; two place-hide-main; G1=$(python3 "$Z/place.py" bubble | sort -t' ' -k3 -n | awk '$3>0 && $3==960 {print $11}')
puppet move "$SX" $((SY+500)); sleep 1; puppet move "$SX" $((SY+899)); sleep 1.4; two place-hide-second; G2=$(python3 "$Z/place.py" bubble | tee /dev/stderr | awk -v x="${SX%.*}" '$3==x {print $11}'); puppet key esc; sleep 0.8
echo "  bubbles before: $F1"; echo "  bubbles after:  $F2"
judge "a dock that comes up stays under the bubble, main display" "$([ -n "$G1" ] && echo 1 || echo 0)" "$(within "${G1:-x}" -200 200)" "$(within "${G1:-x}" 18 60)" "space ${G1:-?}"
judge "a dock that comes up stays under the bubble, second display" "$([ -n "$G2" ] && echo 1 || echo 0)" "$(within "${G2:-x}" -200 200)" "$(within "${G2:-x}" 18 60)" "space ${G2:-?}"
puppet move 960 500; sleep 2; line 960 1079 1.4; stands "the box of Swoop over a dock that came up, main display" box 1; two place-hide-box-1; puppet key esc; sleep 0.5; puppet move "$SX" $((SY+500)); sleep 1; line "$SX" $((SY+899)) 1.4; stands "the box of Swoop over a dock that came up, second display" box 1; two place-hide-box-2; puppet key esc; sleep 0.5
puppet move 960 500; sleep 1; puppet key ctrl+opt+shift+cmd+m; sleep 1; FR=$(hand frame TextEdit); FOOT=$(echo "$FR" | awk '{print $(NF-2)+$NF}'); echo "  tiled with a dock that hides: $FR"; judge "a tiled window still ends over the dock, and at the bottom when the dock hides" "$(is "$(has "$FR" TextEdit)" 1)" "$([ "$UP" != "$FOOT" ] && echo 1 || echo 0)" "$(both "$(within "$UP" 940 1000)" "$(is "$FOOT" 1080)")" "foot $UP with the dock, $FOOT with one that hides"

section "displays without a dock of Perch"
quit; defaults write $D autohide -bool false; defaults write $D perDisplay -bool false; start; closewin; open -a TextEdit; sleep 1; bubble; python3 "$Z/place.py" bubble; two place-one-dock; LOW=$(python3 "$Z/place.py" bubble | awk '/^N/ {print $5}'); puppet key esc; sleep 0.8; judge "the bubble on a display without a dock is near its bottom" "$([ -n "$LOW" ] && echo 1 || echo 0)" 1 "$(within "$((SY+900-${LOW:-0}))" 8 110)" "$((SY+900-${LOW:-0})) points over the bottom"
quit; defaults delete $D perDisplay; defaults write $D dockEnabled -bool false; start; closewin; open -a TextEdit; sleep 1; bubble; python3 "$Z/place.py" bubble; puppet screens | cut -c1-140; two place-no-dock; puppet key esc
quit; defaults write $D dockEnabled -bool true; kill $VD; sleep 2; rm -f "$SUP/shortcuts.json"; [ -f "$W/shortcuts.kept" ] && cp "$W/shortcuts.kept" "$SUP/shortcuts.json"; pkill -9 TextEdit
