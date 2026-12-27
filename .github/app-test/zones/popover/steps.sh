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

section "from the dock, as a control"
B=$(W); C "Pomodoro settings" AXButton 1; shot dock-open; puppet windows Perch; [ "$(W)" -gt $B ] && echo "a dock popover shows on this Mac" || echo "NO dock popover on this Mac"
puppet key esc; sleep 1; shot dock-closed

section "Timer tab"
for i in 1 2; do
  hoverpill; tab Timer; B=$(W); read -r X Y < <(puppet find "Pomodoro settings" --role AXButton --exact | sed -E 's/.*\[([0-9]+),([0-9]+) .*/\1 \2/' | awk '$2 < 260' | head -1); echo "button at $X $Y"
  puppet click $((X+13)) $((Y+11)); sleep 1; shot tab-$i; puppet windows Perch; opened "timer $i" $B "Start focus automatically"
  sleep 3; isopen && pass "timer $i: the panel stays while the small window is up" || fail "timer $i: the panel went away under it"
  if [ $i = 1 ]; then puppet key esc; else puppet click 330 760; fi; sleep 1; gone "timer $i" $B; shuts "timer $i"; shot tab-$i-left
done
hoverpill; tab Timer; puppet click $((X+13)) $((Y+11)); sleep 1; tab Shelf; sleep 1; shot tab-changed; gone "another tab" $B; shuts "another tab"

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
  puppet key esc; sleep 1; gone "volume $how" $B; shuts "volume $how"; shot volume-$how-left
  [ $how = playing ] && { os -e 'tell application "Music" to pause'; sleep 3; }
done
os -e 'tell application "Music" to play'; sleep 2; hoverpill; tab Widgets; C Volume AXButton 1
os -e 'tell application "Music" to quit'; sleep 5; shot player-gone; shuts "the player quits under it"

section "the dock hides again afterwards"
defaults read $D 2>/dev/null | grep -i hide
crashes; echo "FAILS $FAILS"
