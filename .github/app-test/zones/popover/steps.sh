# Temporary: do the small windows of the Timer tab and the music card open, close, and let the panel go?
source .github/app-test/zones/notch/common.sh
C() { puppet clickon "$1" --exact ${2:+--role $2} >/dev/null || echo "no button $1"; sleep ${3:-0.9}; }
W() { puppet windows Perch | grep -c '#'; }
shuts() { away; sleep 3; if isopen; then fail "$1: the panel is still open 4 s after leaving"; else pass "$1: the panel closes after leaving"; fi; }
# opened NAME BEFORE TEXT: a window more than before, and its content can be read
opened() { local n; n=$(W); [ "$n" -gt "$2" ] && pass "$1: a small window came ($2 to $n)" || fail "$1: no new window ($2, $n)"; puppet find "$3" >/dev/null 2>&1 && pass "$1: it shows $3" || fail "$1: $3 is nowhere"; }
gone() { local n; n=$(W); [ "$n" -le "$2" ] && pass "$1: the small window is gone" || fail "$1: the small window stays ($n)"; }

start; sleep 1; quit
python3 - "$SUP/layout.json" <<'PY'
import json, sys, uuid
p = sys.argv[1]; d = json.load(open(p)); d["spaces"][0]["tiles"].insert(0, {"id": str(uuid.uuid4()), "kind": "pomodoro", "size": "medium"}); json.dump(d, open(p, "w"))
PY
echo '[{"id":"m1","kind":"music","size":"wide"},{"id":"d1","kind":"date","size":"compact"}]' > "$SUP/notch.json"
start; closewin; textedit; shot dock; puppet windows Perch

who() { echo "keys: $(puppet front), focused window of Perch: $(osascript -e 'tell application "System Events" to tell process "Perch" to get {name, subrole} of (value of attribute "AXFocusedWindow")' 2>&1 | head -c 160)"; }
# ends HOW: the ways a person closes a small window
ends() { case "$1" in esc) puppet key esc ;; other) puppet click 300 420 ;; late) sleep 4; puppet key esc ;; panel) puppet click 1000 16 ;; esac; sleep 1; }

section "from the dock"
for how in esc other late; do
  B=$(W); C "Pomodoro settings" AXButton 1; who; opened "dock, $how" $B "Start focus automatically"; ends $how; shot dock-$how; gone "dock, $how" $B; [ "$(W)" -gt $B ] && { puppet key esc; sleep 1; }; back
done

section "Timer tab"
for how in esc other late panel; do
  hoverpill; tab Timer; B=$(W); read -r X Y < <(puppet find "Pomodoro settings" --role AXButton --exact | sed -E 's/.*\[([0-9]+),([0-9]+) .*/\1 \2/' | awk '$2 < 260' | head -1); echo "button at $X $Y"
  puppet click $((X+13)) $((Y+11)); sleep 1; who; opened "timer, $how" $B "Start focus automatically"
  isopen && pass "timer, $how: the panel stays while the small window is up" || fail "timer, $how: the panel went away under it"
  ends $how; gone "timer, $how" $B; shot timer-$how
  [ $how = esc ] && { isopen && pass "one Escape closes the small window only" || echo "NOTE one Escape closed the panel too"; }
  shuts "timer, $how"; back
done
hoverpill; tab Timer; B=$(W); puppet click $((X+13)) $((Y+11)); sleep 1; tab Shelf; sleep 1; shot tab-changed; gone "another tab" $B; shuts "another tab"

section "music"
python3 - <<'PY'
import math, struct, wave
r = 22050; one = b"".join(struct.pack("<h", int(6000 * math.sin(2 * math.pi * 220 * i / r))) for i in range(r)); w = wave.open("/tmp/s1.wav", "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(r); w.writeframes(one * 420); w.close()
PY
afconvert -f m4af -d aac /tmp/s1.wav /tmp/s1.m4a
guard 60 osascript -e 'tell application "Music" to activate'; sleep 7; AXAPP=Music puppet clickon "Start Listening" --role AXButton; sleep 3; AXAPP=Music puppet clickon "Not Now" --role AXButton; sleep 2
os -e 'tell application "Music"' -e 'set t to add POSIX file "/tmp/s1.m4a"' -e 'delay 1' -e 'set name of t to "Branch Song"' -e 'set artist of t to "The Test Birds"' -e 'end tell'
os -e 'tell application "Music" to set song repeat to all'; os -e 'tell application "Music" to play library playlist 1'; sleep 2; back; away
for how in playing paused; do
  hoverpill; tab Widgets; sleep 0.6; B=$(W); C Volume AXButton 1; shot volume-$how; puppet windows Perch; opened "volume $how" $B "Volume of the player"
  who; [ $how = playing ] && ends esc || ends other; gone "volume $how" $B; shuts "volume $how"; shot volume-$how-left
  [ $how = playing ] && { os -e 'tell application "Music" to pause'; sleep 3; }
done
os -e 'tell application "Music" to play'; sleep 2; hoverpill; tab Widgets; C Volume AXButton 1
os -e 'tell application "Music" to quit'; sleep 4; pkill -x Music; sleep 4; pgrep -x Music && echo "NOTE Music still runs"; shot player-gone; puppet find "Volume" --role AXButton --exact || echo "the card is gone"; shuts "the player quits under it"

section "the dock hides again afterwards"
defaults read $D 2>/dev/null | grep -i hide
crashes; echo "FAILS $FAILS"
