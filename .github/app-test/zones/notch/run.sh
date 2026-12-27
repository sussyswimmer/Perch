# app: 0.19.0
# os: macos-26
# minutes: 40
source .github/app-test/zones/notch/common.sh
sudo systemsetup -settimezone America/New_York 2>/dev/null; date
C() { puppet clickon "$1" --exact ${2:+--role $2} >/dev/null || echo "no button $1"; sleep 0.9; }
quit; mkdir -p "$SUP"; echo '[{"id":"m1","kind":"music","size":"wide"},{"id":"d1","kind":"date","size":"compact"},{"id":"d2","kind":"digitalClock","size":"compact"}]' > "$SUP/notch.json"
kinds() { python3 -c "import json,sys; print([(t['kind'], t['size'], t.get('label')) for t in json.load(open(sys.argv[1]))])" "$SUP/notch.json"; }

section "K music"
W="This is a made up song about a bird on a branch. It goes on for a little while, so that there is time to press the buttons. The bird sat on the branch and sang. It sang in the morning. It sang in the evening. Then it flew to another branch, and it sang there too."
for i in 1 2 3; do say -o /tmp/s$i.aiff "Song number $i. $W $W $W $W $W $W $W $W"; afconvert -f m4af -d aac /tmp/s$i.aiff /tmp/s$i.m4a; done; ls -la /tmp/s*.m4a; nt image /tmp/cover.png 600 600 1 - -
guard 60 osascript -e 'tell application "Music" to activate'; sleep 7; AXAPP=Music puppet axpress "Start Listening" --role AXButton; sleep 4; AXAPP=Music puppet find "Start Listening" && { AXAPP=Music puppet clickon "Start Listening"; sleep 3; }; shot music-welcome
os -e 'tell application "Music"' -e 'set p to make new user playlist with properties {name:"Perches"}' -e 'repeat with i from 1 to 3' -e 'set t to add POSIX file ("/tmp/s" & i & ".m4a") to p' -e 'delay 1' -e 'set name of t to (item i of {"Branch Song", "Amazing Grace", "A Third Song With A Really Long Title That Does Not Fit On Any Card At All"})' -e 'set artist of t to (item i of {"The Test Birds", "Judy Collins", "Somebody"})' -e 'end repeat' -e 'get name of every track of p' -e 'end tell'
os -e 'tell application "Music" to set data of artwork 1 of (every track of playlist "Perches") to (read (POSIX file "/tmp/cover.png") as picture)'
os -e 'tell application "Music" to set shuffle enabled to false'; os -e 'tell application "Music" to set song repeat to all'; os -e 'tell application "Music" to play playlist "Perches"'; sleep 2
M() { os -e 'tell application "Music" to get {name of current track, player state as string, player position, sound volume, shuffle enabled}'; }
M; start; closewin; back; away; panel music-pill; hoverpill; tab Widgets; sleep 1; panel music-widget; puppet ax Perch 7 | grep "AXButton\|AXSlider\|AXValueIndicator" | sed -n 1,30p
C Pause; sleep 0.6; M; panel music-paused; C Play; sleep 0.6; M; C "Next Track"; sleep 1.5; M; panel music-next; C "Next Track"; sleep 1.5; panel music-long; C "Previous Track"; C "Previous Track"; sleep 1.2; M
C "Turn Shuffle On"; sleep 0.6; M; C "Turn Shuffle Off"; sleep 0.6; M; C "Add to Favorites"; sleep 1; panel music-liked
read -r X Y < <(puppet center "Position in the track"); echo "bar at $X $Y"; [ -n "$X" ] && { puppet click $X $Y; sleep 1.5; M; puppet drag $X $Y $((X+60)) $Y 0.6; sleep 1.2; M; panel music-seek; }
C Volume; panel volume; puppet ax Perch 7 | grep -i "slider" | head; puppet key esc; sleep 0.5; away
puppet find "Style" | head -3
for s in fullArt artSide light vinyl sleeve glow; do quit; sed -i '' -E 's/("id" *: *"m1")/\1/' "$SUP/notch.json"; python3 - "$SUP/notch.json" $s <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); [x.update(label=sys.argv[2]) for x in t if x["kind"] == "music"]; json.dump(t, open(sys.argv[1], "w"))
PY
start >/dev/null; closewin; back; sleep 1; hoverpill; tab Widgets; sleep 0.6; panel card-$s; away; done
hoverpill; tab Widgets; puppet rclick 760 80; sleep 0.8; shot music-menu; nt menu "Record"; sleep 0.8; kinds; hoverpill; panel style-changed; away

section "J remove a widget"
hoverpill; tab Widgets; C "Rearrange, resize, swap or remove widgets"; C "Remove Date"; panel removed; kinds; C "Done rearranging"; away

section "L players"
hoverpill; tab Widgets; puppet rclick 760 80; sleep 0.8; nt menu "Float on"; sleep 1.5; away; shot floating; puppet windows Perch | head -5; puppet drag 1790 150 1400 500 0.8; sleep 0.8; shot floating-moved
quit; start; closewin; back; puppet windows Perch | head -4; echo "after a restart: is the floating player back"
hoverpill; tab Widgets; C "Full-Screen Player"; sleep 2; shot full; puppet windows Perch | head -4; M; puppet key space; sleep 1.4; M; shot full-paused; puppet key space; sleep 1.4; M; puppet key right; sleep 1.5; M; puppet key left; sleep 1; M
C "Show Lyrics"; sleep 4; shot full-lyrics; C "This week's listening"; sleep 0.6; shot full-stats; C "This week's listening"; C "Style"; sleep 0.4; shot full-style-menu; puppet key esc; sleep 0.8; puppet windows Perch | head -3
C "Sleep timer"; shot full-sleep; puppet key esc; sleep 0.5; C "Sound output"; shot full-output; puppet key esc; sleep 0.6; puppet windows Perch | head -3
puppet key esc; sleep 1; shot full-closed; echo "front $(puppet front)"; puppet windows Perch | head -4
for s in fullArt particles glow; do quit; defaults write $D music.playerStyle $s; start >/dev/null; closewin; back; sleep 1; hoverpill; tab Widgets; C "Full-Screen Player"; sleep 2; shot full-$s; puppet key space; sleep 0.8; puppet key space; puppet key esc; sleep 0.8; puppet windows Perch | head -2; done
os -e 'tell application "Music" to pause'; sleep 4; away; panel paused-pill; os -e 'tell application "Music" to quit'; sleep 5; panel gone-pill; hoverpill; tab Widgets; panel gone-widget; away

section "N midnight"
sudo systemsetup -setusingnetworktime off >/dev/null; quit; start; closewin; back; hoverpill; tab Calendar; C "Open as a window"; away; sleep 0.8
sudo date "$(date +%m%d)2358$(date +%Y).50"; sleep 5; shot before-midnight; for i in 1 2 3; do sleep 60; date; done; shot after-midnight; puppet find "Today" | head -2
sudo systemsetup -setusingnetworktime on >/dev/null; crashes; tail -5 "$OUT/perch-err.log"; echo "FAILS $FAILS"
