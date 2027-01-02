# Temporary: read by app.sh. The bar: its Spaces by key and by click, editing, and hiding itself.
line() { puppet windows Perch | grep '"Perch" layer 20 ' | head -1; }
# spot: the bar's window as left, top, width, height
spot() { line | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'; }
layout() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$L" "$1" 2>/dev/null; }
# becomes WHAT EXPRESSION VALUE: the saved layout says so within four seconds
becomes() { local i; for i in $(seq 1 20); do [ "$(layout "$2")" = "$3" ] && { pass "$1"; return; }; sleep 0.2; done; fail "$1: $(layout "$2")"; }

section "the bar: Spaces"
stop || true; rm -f "$L"; puppet move 400 300; start "makes a first layout"; stop
python3 - "$L" <<'P'
import json, sys
d = json.load(open(sys.argv[1])); one = d["spaces"][0]
tile = lambda id, kind, size: {"id": id, "kind": kind, "size": size}
d["spaces"] = [dict(one, id="s-one", pinned=[], tiles=[tile("a", "date", "medium"), tile("b", "trash", "compact"), tile("c", "downloads", "compact")]),
               dict(one, id="s-two", pinned=[], tiles=[tile("d", "monthGrid", "medium")])]
d["current"] = 0; json.dump(d, open(sys.argv[1], "w"))
P
start "runs with two Spaces"; open -a Finder; sleep 2; shot bar-one; tree 30
becomes "starts on the first Space" 'd["current"]' 0
puppet key ctrl+cmd+right; becomes "Control-Command-Right goes to the next Space" 'd["current"]' 1; sleep 1; shot bar-two; tree 30
[ "$(layout 'd["current"]')" = 1 ] && { puppet key ctrl+cmd+left; becomes "Control-Command-Left goes back" 'd["current"]' 0; } || fail "Control-Command-Left goes back: never was on the second"; sleep 1
T=$(where Trash --exact); echo "Trash at ${T:-nowhere}"; read -r X Y <<<"${T:-960 1034}"
puppet move $((X-6)) "$Y"; sleep 0.2; puppet move "$X" "$Y"; sleep 1.2; shot bar-strip
P=$(where "Space 2"); echo "Space 2 at ${P:-nowhere}"
if [ -n "$P" ]; then
  # Up along the icon: the pointer must not count as gone on its way to the row above the bar.
  read -r SX SY <<<"$P"; for d in 20 40 60; do puppet move "$X" $((Y-d)); sleep 0.1; done; puppet move "$SX" "$SY"; sleep 0.5; shot bar-strip-reached
  puppet click "$SX" "$SY"; becomes "a click on 2 shows the second Space" 'd["current"]' 1
  # The bar of the second Space is short, and the pointer is beside it now: the row of Spaces went with it.
  # Over the edge of the bar, not over the calendar: its card would open and lie over the row.
  puppet move $((960-66)) $((Y+2)); sleep 1; shot bar-two-strip; P=$(where "Space 1"); echo "Space 1 at ${P:-nowhere}"; [ -n "$P" ] && puppet click $P; becomes "a click on 1 goes back" 'd["current"]' 0
else fail "the Spaces show over the bar"; tree 60; fi
puppet move 400 300; sleep 1; where "Space 2" | grep -q . && fail "the Spaces go with the pointer" || pass "the Spaces go with the pointer"

section "the bar: editing"
puppet move $((X-6)) "$Y"; sleep 0.2; puppet rclick "$X" "$Y"; sleep 1.2; shot bar-menu; puppet type "Edit"; sleep 0.3; puppet key return; sleep 1.5; shot bar-editing; tree 60
where Done --exact | grep -q . && pass "Edit Dock starts editing" || fail "Edit Dock starts editing"
read -r _ _ AW _ <<<"$(puppet find "Add Widgets" --exact | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"
[ "${AW:-0}" -ge 90 ] && pass "Add Widgets has room for its words: $AW wide" || fail "Add Widgets has room for its words: ${AW:-not there}"
P=$(where "Remove Trash"); echo "minus at ${P:-nowhere}"
if [ -n "$P" ]; then puppet click $P; becomes "the minus takes a tile away" '",".join(t["id"] for t in d["spaces"][0]["tiles"])' a,c
else fail "a tile shows its minus"; fi
T=$(where Downloads --exact); echo "Downloads at ${T:-nowhere}"
if [ -n "$T" ]; then
  read -r X Y <<<"$T"; puppet drag "$X" "$Y" $((X-170)) "$Y" 1.2 0.5; sleep 1; shot bar-moved
  becomes "a tile moves while editing" '",".join(t["id"] for t in d["spaces"][0]["tiles"])' c,a
fi
P=$(where Done --exact); [ -n "$P" ] && puppet click $P; sleep 1.2; puppet move 400 300; sleep 0.8; shot bar-edited
where Done --exact | grep -q . && fail "Done ends editing" || pass "Done ends editing"
where "Remove Downloads" | grep -q . && fail "no minus after Done" || pass "no minus after Done"

section "the bar: hiding itself"
stop || fail "quits after editing"; defaults write $D autohide -bool true
H=$(puppet screens | sed -nE 's/^[^(]*\(([^)]*)\).*/\1/p' | head -1 | awk -F', ' '{print int($4)}'); H=${H:-1080}
start "runs with a bar that hides"; puppet move 400 300; sleep 3; shot hide-away; echo "screen $H, window: $(line)"
read -r BX BY BW BH <<<"$(spot)"; M=$((BX+BW/2)); A=$BY
where Downloads --exact | grep -q . && echo "the tiles still have places while the bar is away"
rest "the hidden bar at rest" 4
puppet move "$M" 600; sleep 0.3; puppet move "$M" $((H-1)); sleep 1.5; shot hide-back; read -r BX BY BW BH <<<"$(spot)"; B=$BY; echo "away at ${A:-none}, back at ${B:-none}"
[ -n "$B" ] && [ "${B:-0}" -lt "${A:-99999}" ] && pass "the bar comes back at the lower edge" || fail "the bar comes back at the lower edge: $(line)"
puppet move "$M" $((H-45)); sleep 3; read -r _ BY _ _ <<<"$(spot)"; [ "$BY" = "$B" ] && pass "it stays while the pointer is on it" || fail "it stays while the pointer is on it: $(line)"
puppet move 400 300; sleep 3; read -r _ BY _ _ <<<"$(spot)"; [ "$BY" = "$A" ] && pass "it goes again when the pointer leaves" || fail "it goes again when the pointer leaves: $(line)"
# In quick turns: it must end where the pointer left it.
for n in 1 2 3; do puppet move "$M" $((H-1)); sleep 0.5; puppet move "$M" 500; sleep 0.5; done; sleep 3
read -r _ BY _ _ <<<"$(spot)"; [ "$BY" = "$A" ] && pass "it is away after quick turns" || fail "it is away after quick turns: $(line)"
stop || fail "quits while hidden"; defaults delete $D autohide; rm -f "$L"
