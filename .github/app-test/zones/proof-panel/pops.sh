section "7 small windows of the panel's buttons"
back; n_() { puppet windows Perch | wc -l | xargs; }
pops() { local a b; a=$(n_); puppet click $1 $2; sleep 1.2; b=$(n_); shot "pop-$3"; [ "$b" -gt "$a" ] && pass "$3 opens" || fail "$3 opens nothing ($a windows, then $b)"; puppet key esc; sleep 0.6; away; sleep 1.5; yes_ "$3: the panel closes once the pointer has left" closed; }
hoverpill; tab Timer; pops $(puppet find "Pomodoro settings" --role AXButton --exact | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '$2 < 260 {print int($1+$3/2), int($2+$4/2)}' | head -1) "Pomodoro settings"
closewin; quit; echo '[{"id":"m1","kind":"music","size":"wide"},{"id":"d1","kind":"date","size":"compact"}]' > "$SUP/notch.json"
python3 - <<'PY'
import math, struct, wave
w = wave.open("/tmp/song.wav", "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050); w.writeframes(b"".join(struct.pack("<h", int(3000 * math.sin(2 * math.pi * 220 * i / 22050))) for i in range(22050)) * 300); w.close()
PY
afconvert -f m4af -d aac /tmp/song.wav /tmp/song.m4a; guard 60 osascript -e 'tell application "Music" to activate'; sleep 6; AXAPP=Music puppet clickon "Start Listening" --role AXButton >/dev/null 2>&1; sleep 2; AXAPP=Music puppet clickon "Not Now" --role AXButton >/dev/null 2>&1
os -e 'tell application "Music"' -e 'set t to add POSIX file "/tmp/song.m4a"' -e 'delay 1' -e 'set name of t to "Branch Song"' -e 'set artist of t to "The Test Birds"' -e 'play t' -e 'end tell' | cut -c1-120
start; closewin; textedit; sleep 1; hoverpill; tab Widgets; sleep 0.8; panel music; pops $(puppet find Volume --role AXButton --exact | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '$2 < 260 {print int($1+$3/2), int($2+$4/2)}' | head -1) Volume; osascript -e 'tell application "Music" to quit' >/dev/null 2>&1
