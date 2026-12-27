# app: 0.19.0
# os: macos-26
# minutes: 42
source .github/app-test/zones/notch/common.sh
sudo systemsetup -settimezone America/New_York 2>/dev/null; date
start; closewin; textedit
day() { date -v"$1"d +%Y-%m-%d; }

section "I calendar"
nt events add "Afternoon only|$(day +1) 14:00|$(day +1) 15:00" "Early one|$(day -1) 06:00|$(day -1) 07:00" "Late one|$(day -1) 20:00|$(day -1) 21:00" \
  "Before ten|2027-03-13 10:00|2027-03-13 11:00" "Spring ten|2027-03-14 10:00|2027-03-14 11:00" "Spring after|2027-03-15 10:00|2027-03-15 11:00" "Autumn ten|2027-11-07 10:00|2027-11-07 11:00"
C() { puppet clickon "$1" --role AXButton --exact >/dev/null || echo "no button $1"; sleep 0.9; }
hoverpill; tab Calendar; sleep 1; panel cal-today; C "The day after"; panel cal-tomorrow; C "The day before"; C "The day before"; panel cal-yesterday; C "The day before"; panel cal-two-before; C Today; panel cal-back-today
puppet scroll 900 110 0 -400; sleep 0.6; panel cal-scrolled
C "The month after"; C "The month after"; C "The month after"; panel cal-march; C "March 13, 2027"; panel cal-mar13; C "March 14, 2027"; panel cal-mar14; puppet find "Spring ten"; C "March 15, 2027"; panel cal-mar15; puppet find "Spring after"
for i in 1 2 3 4 5 6 7 8; do C "The month after"; done; C "November 7, 2027"; panel cal-nov7; puppet find "Autumn ten"
for i in $(seq 1 9); do C "The month before"; done; panel cal-feb; C "The month after"; C "The month after"; C "The month after"; panel cal-may; for i in 1 2 3; do C "The month after"; done; panel cal-aug
C Today; away; hoverpill; tab Calendar; nt events add "Put in just now|$(day +0) $(date -v+1H +%H):00|$(day +0) $(date -v+1H +%H):30" | tail -1; sleep 2; panel cal-new-event; away

section "J widgets"
hoverpill; tab Widgets; C "Add a widget"; nt menu "Presets" hover; sleep 0.5; nt submenu "Everyday"; sleep 1
kinds() { python3 -c "import json,sys; print([(t['kind'], t['size']) for t in json.load(open(sys.argv[1]))])" "$SUP/notch.json" 2>&1 || head -c 300 "$SUP/notch.json"; }
kinds; hoverpill; tab Widgets; C "Rearrange, resize, swap or remove widgets"; panel edit; puppet find "Size:"; 
read -r X Y < <(puppet center "Size:" --role AXButton); puppet click $X $Y; sleep 0.8; panel edit-size; kinds
puppet drag 700 120 1010 120 1.0; sleep 0.9; panel edit-moved; kinds; puppet drag 1010 120 640 120 1.0; sleep 0.9; panel edit-moved-back; kinds
puppet clickon "Swap for another widget" --role AXButton >/dev/null; sleep 0.6; nt menu "Clock" hover; sleep 0.5; nt submenu "Digital"; sleep 0.8; hoverpill; panel edit-swapped; kinds
puppet clickon "Remove " --role AXButton >/dev/null; sleep 0.8; panel edit-removed; kinds; C "Done rearranging"; panel edit-done; away
restart; closewin; back; kinds; hoverpill; tab Widgets; panel widgets-restarted
puppet rclick 640 120; sleep 0.7; shot tile-menu; puppet key esc; sleep 0.4; away
for i in 1 2 3 4; do hoverpill; tab Widgets; read -r X Y < <(puppet center "Add a widget" --role AXButton); [ -n "$X" ] && [ "$X" -gt 1330 ] && puppet scroll 900 110 0 -900; C "Add a widget"; nt menu "System" hover; sleep 0.4; nt submenu "System Monitor"; sleep 0.8; done; kinds; hoverpill; tab Widgets; panel widgets-many; puppet scroll 900 110 0 -1500; sleep 0.6; panel widgets-many-end; away

section "J2 the timer's buttons on the pill"
quit; defaults write $D countdown.minutes -float 5; start; closewin; back; hoverpill; tab Timer; C "Start timer"; away; panel pill-timer
puppet move 976 120; puppet click 974 16; sleep 0.25; panel pill-paused; away; sleep 1; panel pill-paused-2; sleep 2; panel pill-paused-3
puppet move 994 120; puppet click 994 16; sleep 0.3; panel pill-stopped; away; panel pill-stopped-2; hoverpill; tab Timer; panel pill-stopped-tab; away

section "K music"
say -o /tmp/song.aiff "This is a made up song about a bird on a branch. It goes on for a little while, so that there is time to press the buttons. The bird sat on the branch and sang. It sang in the morning. It sang in the evening. Then it flew to another branch, and it sang there too. This is still the same song about a bird on a branch. It goes on for a little while longer."
afconvert -f m4af -d aac /tmp/song.aiff /tmp/song.m4a
nt image /tmp/cover.png 600 600 1 - -
guard 60 osascript -e 'tell application "Music" to activate'; sleep 7; AXAPP=Music puppet clickon "Start Listening" --role AXButton; sleep 3; shot music-welcome; AXAPP=Music puppet find "Not Now"; AXAPP=Music puppet find "Continue"
os -e 'tell application "Music"' -e 'set t to add POSIX file "/tmp/song.m4a"' -e 'delay 1' -e 'set name of t to "Branch Song"' -e 'set artist of t to "The Test Birds"' -e 'set album of t to "Perches"' -e 'end tell'
os -e 'tell application "Music" to set data of artwork 1 of track 1 of library playlist 1 to (read (POSIX file "/tmp/cover.png") as picture)'
os -e 'tell application "Music" to set song repeat to one'; os -e 'tell application "Music" to play track 1 of library playlist 1'; sleep 3
os -e 'tell application "Music" to get {name of current track, player state, player position, sound volume, count of artworks of current track}'
M() { os -e 'tell application "Music" to get {player state as string, player position, sound volume}'; }
back; away; panel music-pill; hoverpill; tab Widgets; panel music-widgets; puppet ax Perch 6 | grep -i "branch\|position\|track\|pause\|full-screen\|volume" | head -20
C Pause; M; panel music-paused; C Play; M
puppet find "Position in the track"; read -r X Y < <(puppet center "Position in the track"); echo "bar at $X $Y"; [ -n "$X" ] && { M; puppet click $X $Y; sleep 1.2; M; }
C "Next Track"; M; C "Previous Track"; M; away; sleep 2.5
for s in fullArt artSide light vinyl sleeve glow; do defaults write $D music.cardStyle $s; defaults write $D notch.floatStyle $s; defaults write $D music.floatStyle $s; quit; start >/dev/null; closewin; back; sleep 1.5; hoverpill; tab Widgets; panel card-$s; away; done
grep -h "AppStorage" /dev/null; defaults read $D | grep -i "style\|music"

section "L players"
hoverpill; tab Widgets; puppet rclick 640 120; sleep 0.7; nt menu "Float on"; sleep 1.5; away; shot floating; puppet windows Perch; puppet drag 1790 200 1500 500 0.8; sleep 0.8; shot floating-moved
hoverpill; tab Widgets; puppet rclick 640 120; sleep 0.7; nt menu "Full-Screen"; sleep 2; shot full; puppet front; puppet windows Perch | head -5
M; puppet key space; sleep 1.2; M; shot full-paused; puppet key space; sleep 1.2; M; puppet key right; sleep 1; M
C "Show Lyrics"; sleep 3; shot full-lyrics; C "This week's listening"; shot full-stats; C "Style"; sleep 0.5; shot full-style-menu; puppet key esc; sleep 0.6; puppet windows Perch | head -4
C "Sleep timer"; shot full-sleep; puppet key esc; sleep 0.5; C "Sound output"; shot full-output; puppet key esc; sleep 0.6
puppet click 960 400; puppet key esc; sleep 1; shot full-closed; echo "front $(puppet front)"
for s in fullArt particles glow; do defaults write $D music.playerStyle $s; quit; start >/dev/null; closewin; back; sleep 1.5; hoverpill; tab Widgets; puppet rclick 640 120; sleep 0.7; nt menu "Full-Screen" >/dev/null; sleep 2; shot full-$s; puppet key esc; sleep 0.8; done
quit; start; closewin; back; os -e 'tell application "Music" to pause'; sleep 3.5; panel music-paused-pill; os -e 'tell application "Music" to play'; sleep 2; os -e 'tell application "Music" to quit'; sleep 4; panel music-gone-pill; hoverpill; tab Widgets; panel music-gone; away

section "M lock screen card"
quit; mkdir -p "$OUT/lock"; for s in wide tall; do guard 25 $P --lockscreen-test "$OUT/lock" --shape $s 2>&1 | head -12; done; guard 25 $P --lockscreen-test "$OUT/lock" 2>&1 | head; ls "$OUT/lock"

section "N midnight"
sudo systemsetup -setusingnetworktime off; start; closewin; back; hoverpill; tab Calendar; C "Open as a window"; away; sleep 0.8; shot day-window
sudo date "$(date +%m%d)2359$(date +%Y).45"; date; sleep 30; date; shot after-midnight; hoverpill; sleep 0.5; panel panel-after-midnight; away
puppet clickon "Close this window" --role AXButton; sleep 0.6; hoverpill; tab Calendar; panel panel-calendar-after
sudo systemsetup -setusingnetworktime on; crashes; tail -5 "$OUT/perch-err.log"; echo "FAILS $FAILS"
