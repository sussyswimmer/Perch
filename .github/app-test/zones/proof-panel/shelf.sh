section "7 the shelf and the small windows"
T=~/Shelf; mkdir -p $T/one $T/two; echo first > $T/one/same.txt; echo second > $T/two/same.txt; echo text > $T/notes.txt; echo more > $T/more.txt; nt image $T/plain.jpg 600 400 1 - - ; nt image $T/clear.png 300 300 1 - clear
put() { quit; python3 - "$@" <<'PY'
import plistlib, subprocess, sys
d = plistlib.loads(subprocess.run(["defaults", "export", "dev.perch.Perch", "-"], capture_output=True).stdout); d["shelf"] = sys.argv[1:]
subprocess.run(["defaults", "import", "dev.perch.Perch", "-"], input=plistlib.dumps(d))
PY
start >/dev/null; closewin; back; hoverpill; tab Shelf; }
rm -rf "$SHELFOUT"; put $T/one/same.txt $T/two/same.txt $T/notes.txt $T/gone.txt; C Archive AXButton 1.2; panel archive; puppet find "file is gone" | head -2; ls "$SHELFOUT"
rm -rf /tmp/un; mkdir /tmp/un; ditto -xk "$SHELFOUT"/*.zip /tmp/un; (cd /tmp/un; find . -type f | sort | while read -r f; do echo "   $f: $(cat "$f")"; done); is "same names" "$(cat /tmp/un/same.txt "/tmp/un/same 2.txt" 2>/dev/null | sort | xargs)" "first second"; is "the third" "$(cat /tmp/un/notes.txt 2>/dev/null)" text
put $T/plain.jpg $T/clear.png $T/notes.txt $T/more.txt; panel shelf-four; put $T/plain.jpg $T/clear.png $T/notes.txt $T/more.txt $T/one/same.txt $T/two/same.txt; panel shelf-six; away
echo "--- the settings of the timer, from its tab"
back; hoverpill; tab Timer; W; read -r X Y < <(puppet find "Pomodoro settings" --role AXButton --exact | sed -E 's/.*\[([0-9]+),([0-9]+) .*/\1 \2/' | awk '$2 < 200' | head -1); echo "button at $X $Y"; A=$(puppet windows Perch | wc -l); puppet click $((X+13)) $((Y+11)); sleep 1.2; shot pomodoro; W; B=$(puppet windows Perch | wc -l)
[ "$B" -gt "$A" ] && pass "the small window opens" || fail "Pomodoro settings opens nothing ($A windows before, $B after)"; puppet key esc; sleep 0.5; away; sleep 1.5; yes_ "the panel closes once the pointer has left" closed; panel pomodoro-left; quit; start >/dev/null; closewin; back
