# app: 0.19.0
# os: macos-26
# minutes: 20
source .github/app-test/zones/notch/common.sh
C() { puppet clickon "$1" --exact ${2:+--role $2} >/dev/null || echo "no button $1"; sleep ${3:-0.9}; }
W() { puppet windows Perch | head -6; }
start; sleep 1; quit
python3 - "$SUP/layout.json" <<'PY'
import json, sys, uuid
d = json.load(open(sys.argv[1])); t = d["spaces"][0]["tiles"]; print(t[0]); t.insert(0, {"id": str(uuid.uuid4()), "kind": "pomodoro", "size": "medium"}); json.dump(d, open(sys.argv[1], "w"))
PY
echo '[{"id":"d1","kind":"date","size":"compact"}]' > "$SUP/notch.json"; start; closewin; textedit; shot dock; W

section "V1 the same small window from the dock"
puppet clickon "Pomodoro settings" --exact --role AXButton; sleep 1; shot dock-open; W; puppet key esc; sleep 0.8; W; away

section "V2 from the Timer tab, and then an unrelated button"
for i in 1 2; do hoverpill; tab Timer; read -r X Y < <(puppet find "Pomodoro settings" --role AXButton --exact | sed -E 's/.*\[([0-9]+),([0-9]+) .*/\1 \2/' | awk '$2 < 200' | head -1); echo "button at $X $Y"; puppet click $((X+13)) $((Y+11)); sleep 1; shot tab-$i; W; sleep 2; C "45 minutes" AXButton 1; shot tab-$i-after-45; W; puppet key esc; sleep 0.6; away; sleep 2; isopen && echo "panel still open" || echo "panel closed"; panel tab-$i-left; quit; start >/dev/null; closewin; back; done
hoverpill; tab Timer; puppet click $((X+13)) $((Y+11)); sleep 1; away; sleep 2; isopen && echo "stuck open again"; hoverpill; tab Shelf; away; sleep 2; isopen && echo "still open after another tab"; quit; start; closewin; back

section "Q2 timed passes"
for ms in 80 95 105 150 200; do s=$(python3 -c "print(800 / 184 * $ms / 1000)"); for i in 1 2 3; do puppet move 500 60 4; puppet move 500 14 4; sleep 0.3; nt brush 500 1300 14 $s; sleep 0.5; isopen && echo "$ms: opened" || echo "$ms: shut"; puppet move 1500 600 4; sleep 0.8; done; done
crashes; echo "FAILS $FAILS"
# run 1798373241
