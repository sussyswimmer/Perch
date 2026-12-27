# app: 0.19.0
# os: macos-26
# minutes: 30
. .github/app-test/zones/widgets/common.sh
c() { puppet center "$1" 2>/dev/null | head -1 | tr ',' ' '; }
low() { shot "$1" 0 $((H-460)) $W 460; }
defaults write $D weatherCity -string "Zürich"
T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
section "each card"
lay "$T"; cat /tmp/pos.txt; sleep 4
hover dotClock:m card-clock; texts
hover date:m card-date; texts
hover weather:m card-weather; texts
curl -s "https://api.open-meteo.com/v1/forecast?latitude=47.36667&longitude=8.55&current=temperature_2m,apparent_temperature,wind_speed_10m,weather_code&hourly=temperature_2m&daily=temperature_2m_max,temperature_2m_min,sunrise,sunset&timezone=auto&forecast_days=3" | cut -c1-1500; echo
hover timeConverter:m card-converter; texts
hover cpu:m card-cpu; texts
hover ram:c card-ram; hover network:c card-network; hover disk:c card-disk; hover events:m card-events
hover daysLeft:c no-card-daysleft; hover topCPU:m card-topcpu
section "a card stays away"
away; puppet move 300 1035 2; for i in 1 2 3; do puppet move 1600 1035 12; puppet move 300 1035 12; done; puppet windows Perch | grep -v 'layer 27'; low brushed-past
away; hover dotClock:m again; puppet move 200 300 8; sleep 0.9; puppet windows Perch | grep -v 'layer 27'; low left-the-card
hover dotClock:m again2; read X Y < <(pos date:m); puppet move $X $Y 5; sleep 0.9; low slid-to-date
section "the world clock card"
hover dotClock:m clock0
puppet find Globe; puppet find "Add city"; puppet find "Try another time"
puppet move $(c "Add city") 6; sleep 0.3; puppet click $(c "Add city"); sleep 0.5; puppet type "tokyo"; sleep 0.8; low search-tokyo; texts; puppet key return; sleep 0.8; low added-tokyo; texts; defaults read $D world.cities
for q in "são paulo" "kathmandu" "zürich" "chatham"; do puppet click $(c "Add city"); sleep 0.5; puppet type "$q"; sleep 0.8; puppet key return; sleep 0.8; defaults read $D world.cities; done
low four-cities; texts
puppet click $(c "Add city"); sleep 0.4; puppet type "qqqq"; sleep 0.8; low search-nothing; puppet key return; sleep 0.5; puppet key escape; sleep 0.5; low search-escaped; defaults read $D world.cities
puppet move 200 300 8; sleep 1.2; low left-after-typing; puppet windows Perch | grep -v 'layer 27'
hover dotClock:m clock1
puppet hoveron "Zürich"; sleep 0.6; low hover-cell; puppet find "Remove Z"; puppet clickon "Remove Zürich" ; sleep 0.8; low removed-zurich; defaults read $D world.cities
puppet clickon "Chatham"; sleep 1.2; low chosen-chatham; texts | head -30
read GX GY < <(c Globe); echo "globe $GX $GY"
puppet click $GX $GY; sleep 1.2; low replaced-chatham; defaults read $D world.cities
puppet drag $GX $GY $((GX+80)) $((GY+20)) 0.5; sleep 0.6; low globe-turned
puppet scroll $GX $GY 200; sleep 0.8; low globe-zoomed; puppet move $((GX+20)) $((GY+15)) 4; sleep 0.6; low globe-pointed; puppet click $((GX+20)) $((GY+15)); sleep 1; low globe-clicked; defaults read $D world.cities
puppet scroll $GX $GY -600; sleep 0.8; low globe-far
# out on the open sea, over and over
for d in "-60 0" "-70 -30" "60 40" "0 80"; do set -- $d; puppet click $((GX+$1)) $((GY+$2)); sleep 0.9; defaults read $D world.cities; done; low sea-places; texts | head -30
read CX CY < <(c "Try another time"); puppet drag $CX $CY $((CX+30)) $CY 0.5; sleep 0.6; low curve-dragged; texts | head -12; puppet click $CX $CY; sleep 0.8; low curve-reset; texts | head -8
section "after a new start the cities are the same"
restart; sleep 2; hover dotClock:m clock-after-restart; texts | head -30; defaults read $D world.cities
hover timeConverter:m conv0; puppet click $(c "Add city"); sleep 0.5; puppet type "eucla"; sleep 0.8; puppet key return; sleep 0.8; low converter-eucla; texts | head -30; away; bar converter-tile; texts | grep -i 'eucla\|:'
section "the calendar card"
hover date:m cal0; for i in 1 2 3; do puppet clickon "The month after"; sleep 0.5; done; low calendar-3-later; texts | head -50
for i in 1 2 3 4 5; do puppet clickon "The month before"; sleep 0.3; done; low calendar-2-earlier; puppet clickon "15" --exact; sleep 0.5; low calendar-15; texts | tail -12
section "the system card"
hover cpu:m sys0; for r in GPU Memory Temperature Fan Disk Download Upload Battery CPU; do puppet clickon "$r" --exact >/dev/null || puppet clickon "$r"; sleep 0.4; done; low system-clicked; puppet clickon Download; sleep 0.5; low system-download; texts
section "ends of the bar"
lay "dotClock:m,apps:m,dotClock:w,dotClock:w,dotClock:w,dotClock:w,weather:m,cpu:m" ; python3 $Z/tiles.py "dotClock:m,dotClock:w,dotClock:w,dotClock:w,dotClock:w,weather:m,cpu:m" $W $H $ICON; restart; away
hover dotClock:m end-left; hover cpu:m end-right; hover weather:m near-right
section "a bar too short for the card"
lay "dotClock:m,weather:c"; hover dotClock:m short-bar; hover weather:c short-bar-weather
puppet move $(c "Add city") 6; sleep 0.5; low short-bar-on-card
lay "dotClock:m"; hover dotClock:m single-tile
section "hidden dock, big and small icons"
defaults write $D autohide -bool true; lay "$T"; puppet move 960 500 3; sleep 2; low hidden; puppet move 960 1079 5; sleep 1.2; puppet move $(pos dotClock:m) 5; sleep 1.4; low hidden-card; puppet windows Perch | grep -v 'layer 27'; puppet move $((GX)) $((GY)) 6; sleep 2; low hidden-on-card; puppet move 300 300 5; sleep 2; low hidden-left
defaults write $D autohide -bool false; defaults write $D iconSize -float 96; ICON=96; lay "dotClock:m,date:m,weather:m,cpu:m"; away; bar big; hover weather:m big-weather; hover cpu:m big-cpu
defaults write $D iconSize -float 32; ICON=32; lay "$T"; hover dotClock:m small-clock; defaults delete $D iconSize; ICON=52
defaults write $D bottomGap -float 40; lay "$T"; hover dotClock:m gap-40; defaults delete $D bottomGap
section "the display changes while a card is open"
lay "$T"; hover dotClock:m mode0; puppet mode 1440 900; sleep 0.8; shot mode-1440; puppet windows Perch; sleep 2; shot mode-1440-later; puppet mode 1920 1080; sleep 2; shot mode-back; puppet windows Perch
section "a tile goes while its card is open"
hover dotClock:m menu0; puppet rclick $(pos dotClock:m); sleep 0.8; low tile-menu; puppet clickon "Remove Dot Clock"; sleep 1.2; low tile-removed; puppet windows Perch | grep -v 'layer 27'
section "cards turned off"
settings Behavior; puppet find "Widgets open into"; puppet clickon "Widgets open into" ; sleep 0.5; shot behavior; defaults read $D hoverCards; puppet find "card" 
closewin; hover date:m off-date; defaults write $D hoverCards -bool false; restart; hover date:m off-date-restart; defaults write $D hoverCards -bool true
section "music"
python3 - <<'P'
import wave,struct,math
w=wave.open('/tmp/Test Tone.wav','w'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
w.writeframes(b''.join(struct.pack('<h',int(3000*math.sin(i*0.06))) for i in range(22050*120))); w.close()
P
lay "music:m,music:c,music:w,dotClock:m,date:m,cpu:m,weather:m"; hover music:m music-nothing
open -a Music; sleep 6; shot music-app; guard 20 osascript -e 'tell application "Music" to add POSIX file "/tmp/Test Tone.wav"' 2>&1; sleep 2; guard 20 osascript -e 'tell application "Music" to play (first track of library playlist 1)' 2>&1; sleep 4; guard 10 osascript -e 'tell application "Music" to get {player state as string, player position, name of current track}' 2>&1
hover music:m music-card; texts; away; bar music-tiles
section "a second display"
lay "$T"; bin/vdisplay 1440 900 & V=$!; sleep 5; puppet screens; puppet windows Perch; shot second-main; puppet move -720 600 5; sleep 1; read X Y < <(pos date:m); puppet windows Perch | grep 'layer 20'
puppet move $((X-960-720)) 1035 6; sleep 1.5; shot second-card -1440 180 1440 900; puppet windows Perch | grep -v 'layer 27'
kill $V; sleep 3; puppet windows Perch | grep -v 'layer 27'; shot second-gone
section end
alive && pass "still runs" || fail "gone"; quit; crashes; head -30 "$OUT/perch-err.log"
