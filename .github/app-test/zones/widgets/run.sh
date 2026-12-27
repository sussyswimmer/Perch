# app: 0.19.0
# os: macos-26 macos-15
# minutes: 30
. .github/app-test/zones/widgets/common.sh
sw_vers | tr '\n' ' '; echo
swiftc -O $Z/cardprobe.swift -o /tmp/cardprobe 2>&1 | grep error:
low() { shot "$1" 0 $((H-460)) $W 460; }
month() { puppet ax $D 14 2>/dev/null | grep -oE 'AXStaticText value="(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)"' | grep -oE '[A-Z]{3}"'; }
hint() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText' | grep -E ',(9[56][0-9]) 228x' | grep -oE 'value="[^"]*"'; }
nosettings() { osascript -e 'tell application "System Events" to tell process "Perch" to click (first button of window "Perch Settings" whose subrole is "AXCloseButton")' 2>&1 | head -1; sleep 0.6; }
defaults write $D weatherCity -string "Zürich"
T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
section "a small panel built the same way"
for v in app fillhit nomask noblur; do echo "- $v"; /tmp/cardprobe behind > /tmp/b.txt & B=$!; sleep 1.5; /tmp/cardprobe card $v > /tmp/c.txt & C=$!; sleep 1.5
  puppet move 500 700 5; sleep 0.4; puppet move 735 325 8; sleep 0.4; puppet click 735 325; sleep 0.4; puppet move 750 420 10; sleep 0.5; puppet move 760 430 10; sleep 0.4; puppet scroll 760 430 40; sleep 0.3; puppet click 760 430; sleep 0.4; [ $v = app ] && shot probe 300 200 1100 700
  sed 's/^/   /' /tmp/c.txt; sort /tmp/b.txt | uniq -c | sed 's/^/   /'; kill $C $B; wait $C $B 2>/dev/null; done
section "the arrows of the month, point by point"
lay "$T"; nosettings; hover date:m c0; echo "arrow: $(puppet center 'The month after')"; read X Y < <(puppet center "The month after")
for dx in -6 -4 -2 0 1 2 3 4 6; do A=$(month); puppet click $((X+dx)) $Y; sleep 0.5; echo "click at centre $dx: $A -> $(month) front $(puppet front)"; done; low c1
echo "through accessibility: $(puppet axpress 'The month after')"; sleep 0.5; month
puppet find "15" | head -3
section "with a window of another program behind"
/tmp/cardprobe behind > /tmp/b.txt & B=$!; sleep 2; hover date:m b0; puppet front; month; read X Y < <(puppet center "The month after"); puppet click $X $Y; sleep 0.6; month; puppet click $((X-60)) $((Y+60)); sleep 0.5; low b1; cat /tmp/b.txt
: > /tmp/b.txt; hover dotClock:m b2; puppet click 600 974; sleep 0.6; puppet type "oslo"; sleep 0.6; low b3; echo "typed after a click beside the words:"; cat /tmp/b.txt; puppet key return; sleep 0.6; defaults read $D world.cities 2>&1 | tail -1
: > /tmp/b.txt; hover dotClock:m b4; puppet click 384 975; sleep 0.6; puppet type "oslo"; sleep 0.6; low b5; echo "typed after a click on the words:"; cat /tmp/b.txt; puppet key return; sleep 0.8; defaults read $D world.cities 2>&1 | tail -1
: > /tmp/b.txt; hover dotClock:m b6; for p in "798 843 25" "830 790 25" "760 880 25"; do puppet move $p; sleep 0.8; hint; done; puppet scroll 798 843 200; sleep 0.7; low b7; sort /tmp/b.txt | uniq -c; kill $B; wait $B 2>/dev/null
section "cities: the cross of a cell, search, six cities"
hover dotClock:m d0; for q in "kathmandu" "reykjavik" "suva"; do hover dotClock:m dd >/dev/null; for x in 381 384 387 390 398; do puppet click $x 975; sleep 0.4; done; puppet type "$q"; sleep 0.7; low "typing-$q"; puppet key return; sleep 0.8; defaults read $D world.cities 2>&1 | tail -1; done
hover dotClock:m d1; puppet move 400 830 15; sleep 0.8; low cell-hovered; read X Y < <(puppet center "Remove "); echo "cross at ${X:-none} ${Y:-}"; [ -n "${X:-}" ] && { puppet click $X $Y; sleep 0.8; low cell-removed; defaults read $D world.cities 2>&1 | tail -1; }
section "the switch in Settings"
away; settings Behavior; for i in 1 2 3 4 5 6 7 8; do Y=$(puppet center "Widgets open into a card" 2>/dev/null | cut -d' ' -f2); [ -n "$Y" ] && [ "$Y" -lt 840 ] && break; puppet scroll 1060 700 -120; sleep 0.5; done; echo "row at $Y"; shot switch0; puppet click 1292 $Y; sleep 0.8; defaults read $D hoverCards 2>&1 | tail -1; shot switch1; nosettings; hover date:m switched-off
settings Behavior; for i in 1 2 3 4 5 6 7 8; do Y=$(puppet center "Widgets open into a card" 2>/dev/null | cut -d' ' -f2); [ -n "$Y" ] && [ "$Y" -lt 840 ] && break; puppet scroll 1060 700 -120; sleep 0.5; done; puppet click 1292 $Y; sleep 0.8; defaults read $D hoverCards 2>&1 | tail -1; nosettings; hover date:m switched-on
section "the music card, pause"
python3 - <<'P'
import wave,math,struct
w=wave.open("/tmp/Test Tone.wav","w"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000)
w.writeframes(b"".join(struct.pack("<h",int(3000*math.sin(i/6))) for i in range(8000*240))); w.close()
P
lay "music:m,music:w,dotClock:m,date:m,cpu:m,weather:m"; nosettings; open -a Music; sleep 7; AXAPP=Music puppet clickon "Start Listening"; sleep 3; open -a Music "/tmp/Test Tone.wav"; sleep 6; hover music:m m0
state() { puppet ax $D 14 2>/dev/null | grep -oE 'AXButton desc="(Pause|Play)" help="[a-zA-Z]*" id="[a-z.]*" \[[0-9,]+ 36x32\]|AXStaticText value="[0-9]:[0-9][0-9]"' | sort -u | tr '\n' ' '; echo; }
state; read X Y < <(puppet center "Pause" --exact); echo "pause at $X $Y"; puppet click 635 969; sleep 1.2; state; sleep 2; state; low m1; for dx in -5 5; do puppet click $((635+dx)) 969; sleep 1.5; echo "click at $dx"; state; done; low m2
section end
alive; crashes
