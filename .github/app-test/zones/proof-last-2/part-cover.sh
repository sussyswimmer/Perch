# Temporary: an area picture as usual, and when the capture service of macOS stands still.
section "area picture: as usual"
SH="$HOME/shots"; mkdir -p "$SH"; K4=ctrl+opt+cmd+4
defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shots.freeze -bool true
defaults write $D shots.keys -data "$(data '{"combos":{"full":{"code":20,"mods":6400},"area":{"code":21,"mods":6400},"picker":{"code":23,"mods":6400}},"cleared":[]}')"
for k in 28 29 30 31 184; do defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add $k '<dict><key>enabled</key><false/></dict>'; done; /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u; sleep 1
start; closewin; kit card "$OUT/card.txt" > /dev/null 2>&1 & CARD=$!; sleep 2; head -2 "$OUT/card.txt"
covers() { puppet windows Perch | grep -c "layer 999"; }
ids() { puppet windows Perch | grep "layer 999" | grep -oE '#[0-9]+' | tr '\n' ' '; }
clicks() { grep -c down "$OUT/card.txt"; }
reaches() { local b; b=$(clicks); puppet click 700 620; sleep 0.35; [ "$(clicks)" -gt "$b" ] && echo 1 || echo 0; }
state() { ps -o stat= -p "$R" 2>/dev/null | cut -c1; }
files() { ls "$SH" | wc -l | tr -d ' '; }
hud() { puppet count Annotate --exact --role AXButton 2>/dev/null || echo 0; }
drag() { puppet drag 700 300 1000 500 0.5; }
# exact NAME LABEL READY : saves the picture and compares each pixel with the test card
exact() {
  local i b w; b=$(files); for i in 1 2 3 4 5 6 7 8; do [ "$(hud)" -gt 0 ] && break; sleep 0.3; done; puppet axpress Save --exact --role AXButton > /dev/null 2>&1; for i in 1 2 3 4 5 6 7 8 9 10; do [ "$(files)" -gt "$b" ] && break; sleep 0.2; done
  if [ "$(files)" -gt "$b" ]; then sleep 0.3; cp "$(ls -t "$SH"/*.png | head -1)" "$OUT/$1.png"; w=$(kit where "$OUT/$1.png"); else w="nothing was saved"; fi
  judge "$2" "$3" "$([ "$(files)" -gt "$b" ] && echo 1 || echo 0)" "$(both "$(has "$w" "300x200")" "$(has "$w" "from 700,300")" "$(has "$w" "wrong 0")")" "$w"
}
A=$(reaches); echo "a click reaches the test card: $A"
for n in 1 2 3; do T=$(now); puppet key $K4; waitev "$T" 3 "frames .*999#"; sleep 0.9; C=$(covers); echo "  covers: $(since "$T" | grep -c 'frames .*999#') changes, $(since "$T" | grep frames | grep -oE '^[0-9.]+|999#[0-9]+' | tr '\n' ' ' | cut -c1-120)"; [ $n = 1 ] && { shot area-frozen; }; drag; sleep 0.6; exact "area-$n" "an area picture as usual, try $n" "$(both "$A" "$(is "$C" 1)")"; done
judge "after a picture the screen is free" "$A" 1 "$(both "$(is "$(covers)" 0)" "$(reaches)")" "covers $(covers)"
sleep 1

section "area picture: the capture service stands still"
halt() { R=$(pgrep -x replayd | head -1); [ -n "$R" ] && sudo kill -STOP "$R"; sleep 0.3; echo "  replayd ${R:-is not there}: $(state)"; }
wake() { sudo kill -CONT "$R"; sleep 0.5; echo "  replayd again: $(state)"; }
# gave T : how long after the first cover another window took its place
gave() { since "$1" | grep " frames .*999#" | python3 -c '
import re,sys
first=None
for l in sys.stdin:
    t=float(l.split()[0]); i=set(re.findall(r"999#\d+",l))
    if first is None: first=(t,i); continue
    if i-first[1]: print(round(t-first[0],2)); break'; }
halt; STOPPED=$(is "$(state)" T); T=$(now); puppet key $K4; sleep 0.8; C=$(covers); I=$(ids); F=$(reaches); sleep 1.9; GAVE=$(gave "$T"); G=$(within "${GAVE:-0}" 1.7 3.3); guard 6 see grab "$OUT/live-screen.png"; [ -s "$OUT/live-screen.png" ] || { guard 6 screencapture -x "$OUT/live-screen.png"; }; WORDS=$(hand read "$OUT/live-screen.png" 2>&1 | cut -c1-300)
judge "the clear cover ends after two seconds and the live screen can be drawn on" "$STOPPED" "$(both "$(is "$C" 1)" "$(no "$F")")" "$(both "$G" "$(has "$(letters "$WORDS")" dragtocapture)")" "covers $C ($I), gave way after ${GAVE:-?} s, now $(ids); macOS reads: $WORDS"
puppet key esc; sleep 0.5; judge "Esc ends it and clicks arrive" "$(both "$STOPPED" "$(is "$C" 1)")" 1 "$(both "$(is "$(covers)" 0)" "$(reaches)")" "covers $(covers), replayd $(state)"
T=$(now); puppet key $K4; sleep 0.6; C=$(covers); puppet key esc; sleep 0.35; E=$(covers); X=$(reaches); judge "Esc within the two seconds ends it at once" "$(is "$(state)" T)" "$(is "$C" 1)" "$(both "$(is "$E" 0)" "$X")" "covers $C then $E, a click arrives $X"
T=$(now); puppet key $K4; sleep 0.6; C=$(covers); sleep 2.2; GAVE=$(gave "$T"); G=$(within "${GAVE:-0}" 1.7 3.3); judge "the key again right after it" "$(is "$(state)" T)" "$(is "$C" 1)" "$G" "covers $C, gave way after ${GAVE:-?} s"
B=$(files); T=$(now); drag; sleep 0.4; O=$(covers); X=$(reaches); GRAB=1 notice no-screenshot "$T" "No screenshot" "macOS did not answer. Try again" 15; WAITED=$(since "$T" | grep "notch .*No screenshot" | head -1 | awk -v t="$T" '{printf "%.1f", $1-t}')
judge "an area drawn on the live screen frees the screen and gives up after ten seconds" "$(both "$(is "$(state)" T)" "$G")" "$(is "$O" 0)" "$(both "$X" "$(within "${WAITED:-0}" 9 13)")" "covers $O, a click arrives $X, the notice came after ${WAITED:-?} s"
wake; sleep 3.5; judge "the service answers late: nothing comes up by itself" "$(no "$(is "$(state)" T)")" "$NOTE_SEEN" "$(both "$(is "$(covers)" 0)" "$(is "$(hud)" 0)" "$(is "$(files)" "$B")")" "covers $(covers), thumbnails $(hud), files $B then $(files)"
puppet key $K4; sleep 1; C=$(covers); drag; sleep 0.6; exact area-after "the next picture works" "$(is "$C" 1)"; sleep 1
halt; T=$(now); puppet key $K4; sleep 2.9; GAVE=$(gave "$T"); G=$(within "${GAVE:-0}" 1.7 3.3); I=$(ids); wake; sleep 1.5; J=$(ids); drag; sleep 0.8; echo "  covers $I then $J"; exact area-late "a service that comes back during the choice" "$(both "$G" "$(is "$I" "$J")")"
judge "at the end the screen is free" 1 1 "$(both "$(is "$(covers)" 0)" "$(reaches)")" ""
quit; mkdir -p "$W/freeze"; FC=$(guard 60 "$P" --freeze-check "$W/freeze" 2>&1 | head -30); echo "$FC" | cut -c1-160; judge "Perch's own check of the frozen screen" 1 "$(has "$FC" PASS)" "$(no "$(has "$FC" FAIL)")" ""
kill $CARD
