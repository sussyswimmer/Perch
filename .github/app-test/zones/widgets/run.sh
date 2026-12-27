# app: 0.19.0
# os: macos-26
# minutes: 30
. .github/app-test/zones/widgets/common.sh
low() { shot "$1" 0 $((H-460)) $W 460; }
nosettings() { if puppet windows Perch | grep -q '"Perch Settings"'; then puppet front; osascript -e 'tell application "System Events" to tell process "Perch" to click (first button of window "Perch Settings" whose subrole is "AXCloseButton")' 2>&1 | head -1; sleep 0.6; fi; puppet windows Perch | grep Settings; }
begin() { lay "$1"; nosettings; }
hint() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText' | grep -E ',(9[56][0-9]) 228x' ; }
month() { puppet ax $D 14 2>/dev/null | grep -A0 -E 'AXStaticText value="(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)"'; }
add() { puppet click 500 974; sleep 0.6; puppet type "$1"; sleep 0.8; }
defaults write $D weatherCity -string "Zürich"
T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
section "globe: naming and zoom, nothing behind the card"
begin "$T"; puppet front; hover dotClock:m g0; hint
for p in "798 843 25" "760 800 25" "830 790 25" "840 850 25"; do puppet move $p; sleep 0.7; hint; done; low globe-named; puppet at 798 843
for i in 1 2 3 4 5 6; do puppet scroll 798 843 60; sleep 0.2; done; sleep 0.5; low globe-zoom-in; for i in 1 2 3 4; do puppet scroll 798 843 -60; sleep 0.2; done; low globe-zoom-out
python3 - <<'P'
import subprocess,time
P
section "typing a city"
hover dotClock:m t0; add tokyo; low search-tokyo; puppet key return; sleep 0.8; defaults read $D world.cities
for q in "são paulo" "kathmandu" "zürich" "chatham"; do hover dotClock:m tt >/dev/null; add "$q"; puppet key return; sleep 0.8; defaults read $D world.cities | tail -1; done
hover dotClock:m four; texts | head -11
add "qqqq"; low search-nothing; puppet key return; sleep 0.4; puppet key escape; sleep 0.5; low search-escaped
add "lon"; puppet move 200 300 10; sleep 1.5; low left-while-typing; puppet windows Perch | grep 'layer 21'; puppet click 200 300; sleep 1; low clicked-away; puppet windows Perch | grep 'layer 21'
hover dotClock:m r0; puppet hoveron "Zürich"; sleep 0.8; low hover-cell; puppet find Remove; puppet clickon "Remove Zürich"; sleep 0.8; low removed; defaults read $D world.cities | tail -1
puppet clickon "Kathmandu"; sleep 1.2; low chosen; hint; puppet click 798 843; sleep 1; low replaced; defaults read $D world.cities | tail -1
section "the calendar card, nothing behind"
hover date:m c0; month; puppet clickon "The month after"; sleep 0.6; month; puppet clickon "The month after"; sleep 0.6; month; low cal-two-later; for i in 1 2 3 4; do puppet clickon "The month before"; sleep 0.5; done; month; low cal-two-earlier; puppet clickon "October 14"; sleep 0.6; low cal-day; texts | head -4
section "the same with a window of another app behind"
printf 'line\n%.0s' $(seq 1 400) > /tmp/long.txt; open -a TextEdit /tmp/long.txt; sleep 3; osascript -e 'tell application "TextEdit" to set bounds of front window to {100, 60, 1800, 940}'; sleep 1; puppet windows TextEdit
hover date:m w0; puppet front; month; puppet clickon "The month after"; sleep 0.6; month; puppet front; low w-later; puppet clickon "The month after"; sleep 0.6; month
hover dotClock:m w1; for p in "798 843 25" "830 790 25"; do puppet move $p; sleep 0.7; hint; done; low w-named; puppet scroll 798 843 200; sleep 0.7; low w-zoomed; puppet click 798 843; sleep 1; low w-clicked; defaults read $D world.cities | tail -1
add "oslo"; low w-typing; puppet key return; sleep 1; defaults read $D world.cities | tail -1; osascript -e 'tell application "TextEdit" to get text of front document' | grep -v '^line$' | head -3
hover cpu:m w2; puppet clickon "Memory," ; sleep 0.6; low w-memory
section "the same with Perch Settings behind"
settings General; sleep 1; hover date:m s0; month; puppet clickon "The month after"; sleep 0.8; month; shot s-later; puppet clickon "The month after"; sleep 0.8; month; shot s-later2
hover dotClock:m s1; puppet move 798 843 25; sleep 0.7; hint; puppet scroll 798 843 200; sleep 0.7; low s-zoomed; puppet click 798 843; sleep 1; low s-clicked; defaults read $D world.cities | tail -1
puppet front; nosettings; osascript -e 'tell application "TextEdit" to quit saving no'
section "the converter tile and its card"
hover timeConverter:m v0; puppet find "Add"; puppet click 650 974; sleep 0.6; puppet type "eucla"; sleep 0.8; puppet key return; sleep 0.8; low converter-eucla; away; bar converter-tile; texts | grep -i 'eucla'
puppet scroll $(pos timeConverter:m) 80; sleep 0.5; bar converter-scrolled; texts | grep -i 'eucla'
section "removing a tile and switching cards off"
hover dotClock:m m0; puppet rclick $(pos dotClock:m); sleep 0.8; read X Y < <(pos dotClock:m); puppet clickon "Remove Dot Clock" || { puppet windows Perch; puppet click $((X+72)) $((Y-52)); }; sleep 1.2; low tile-removed; puppet windows Perch
settings Behavior; puppet clickon "Widgets open into" >/dev/null; puppet find "Widgets open" ; Y=$(puppet center "Widgets open into" | cut -d' ' -f2); echo "row at $Y"; shot behavior; puppet click 1292 $Y; sleep 0.8; defaults read $D hoverCards; shot behavior-off; nosettings; hover date:m after-off
defaults write $D hoverCards -bool true
section "display sizes while a card is open"
puppet mode | sort -u | head -30
begin "$T"; hover dotClock:m d0; for s in "1680 1050" "1600 900" "1280 800" "1280 720" "1024 768"; do if puppet mode $s; then sleep 0.7; shot "mode-$(echo $s | tr ' ' x)"; sleep 2; shot "mode-$(echo $s | tr ' ' x)-later"; puppet windows Perch; break; fi; done; puppet mode 1920 1080; sleep 2; shot mode-back; puppet windows Perch
section "a second display"
away; bin/vdisplay 1440 900 & V=$!; sleep 5; puppet screens; read X Y < <(pos date:m); puppet move -720 500 5; sleep 0.5; puppet move $((X-960-720)) 855 8; sleep 1.5; shot second-card -1440 0 1440 900; puppet windows Perch | grep -v 'layer 27'
puppet clickon "The month after"; sleep 0.6; month; shot second-card-later -1440 0 1440 900
kill $V; sleep 3; puppet windows Perch | grep -v 'layer 27'; shot second-gone
section "music"
python3 - <<'P'
import wave,struct,math
w=wave.open('/tmp/Test Tone.wav','w'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
w.writeframes(b''.join(struct.pack('<h',int(3000*math.sin(i*0.06))) for i in range(22050*120))); w.close()
P
begin "music:m,music:c,music:w,dotClock:m,date:m,cpu:m,weather:m"
open -a Music; sleep 7; AXAPP=Music puppet clickon "Start Listening"; sleep 3; shot music-app; open -a Music "/tmp/Test Tone.wav"; sleep 5; guard 15 osascript -e 'tell application "Music" to play' 2>&1; sleep 3; guard 10 osascript -e 'tell application "Music" to get {player state as string, player position, name of current track}' 2>&1; shot music-app2
hover music:m music-card; texts; puppet windows Perch | grep 'layer 21'
puppet clickon "Pause"; sleep 1; guard 10 osascript -e 'tell application "Music" to get {player state as string, player position}' 2>&1; puppet clickon "Play" ; sleep 1; read X Y < <(puppet center "Position in the track"); [ -n "${Y:-}" ] && puppet click $((X+40)) $Y; sleep 1.5; guard 10 osascript -e 'tell application "Music" to get {player state as string, player position}' 2>&1; low music-seek; away; bar music-tiles
section end
alive && pass "still runs" || fail "gone"; quit; crashes; head -30 "$OUT/perch-err.log"
