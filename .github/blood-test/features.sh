# Temporary: read by app.sh. Every tile on the bar, and what opens from it.
D=dev.perch.Perch
count_windows() { puppet windows Perch | grep -c . ; }
where() { puppet center "$@" 2>/dev/null || true; }
# bar TILE...: the bar holds these and nothing else. TILE is kind,size or kind,size,key=value,key=value
bar() {
  python3 - "$L" "$@" <<'P'
import json, sys
path, tiles = sys.argv[1], []
for n, word in enumerate(sys.argv[2:]):
    kind, size, *more = word.split(",")
    one = {"id": f"t{n}-{kind}", "kind": kind, "size": size}
    for m in more:
        k, v = m.split("=", 1); one[k] = v.split(";") if k == "paths" else v
    tiles.append(one)
d = json.load(open(path)); d["spaces"] = d["spaces"][:1]; d["spaces"][0]["tiles"] = tiles; d["spaces"][0]["pinned"] = []
d["current"] = 0
json.dump(d, open(path, "w"))
P
}
# rest WHAT LIMIT: how much of one core Perch takes in 20 seconds, in percent
rest() {
  local a b; a=$(ps -o time= -p "$(pid)"); sleep 20; b=$(ps -o time= -p "$(pid)")
  python3 - "$a" "$b" "$1" "$2" "$(ps -o rss= -p "$(pid)")" <<'P'
import sys
s = lambda t: sum(float(x) * 60**i for i, x in enumerate(reversed(t.strip().split(":"))))
used = (s(sys.argv[2]) - s(sys.argv[1])) / 20 * 100
print("PASS" if used <= float(sys.argv[4]) else "FAIL", f"{sys.argv[3]}: {used:.1f} % of a core, at most {sys.argv[4]}; {int(sys.argv[5]) // 1024} MB")
P
}
tree() { puppet ax $D 14 | cut -c1-170 | grep -v '^ *$' | head -"${1:-220}"; }
# with NAME TILE...: starts again with this bar
with() { local name="$1"; shift; stop || fail "quits before $name"; bar "$@"; start "runs with $name"; sleep 4; puppet move 400 300; sleep 1; shot "$name"; }

section "tiles: time and readings"
with readings dotClock,medium digitalClock,medium numeralClock,compact timeConverter,medium,label=Europe/London date,medium monthGrid,medium daylight,medium monitor,wide cpu,medium ram,medium network,medium disk,medium battery,compact
tree 220
rest "clocks and readings at rest" 8
# A card after a while over the tile, and none once the pointer is gone.
P=$(where "Week "); echo "date at ${P:-nowhere}"
if [ -n "$P" ]; then
  read -r X Y <<<"$P"; A=$(count_windows); puppet move "$X" "$Y"; sleep 2.5; puppet windows Perch; shot card; B=$(count_windows)
  [ "$B" -gt "$A" ] && pass "resting on the date opens its card" || fail "resting on the date opens its card: $A then $B windows"
  puppet move 400 300; sleep 1.5; C=$(count_windows); [ "$C" -le "$A" ] && pass "the card goes with the pointer" || { fail "the card goes with the pointer: $C windows"; puppet windows Perch; }
else fail "the date is on the bar"; fi

section "tiles: music, weather, focus"
with living music,medium pomodoro,medium sounds,medium weather,medium toggles,medium screenTime,medium listening,medium focus,medium topMemory,medium topCPU,medium
tree 220
rest "music, weather and apps at rest" 8
stop; start "runs with the timer" --run pomodoro; T=$(puppet find "24:" 2>/dev/null | head -1); sleep 3; shot pomodoro
echo "timer: ${T:-no 24: to read}"; rest "the timer running" 8

section "tiles: files"
mkdir -p "$HOME/probe/Box" "$HOME/Downloads"; rm -f "$HOME/probe/"*.txt; for n in one two three; do echo $n > "$HOME/probe/$n.txt"; echo $n > "$HOME/Downloads/$n.txt"; done
defaults delete $D shelf 2>/dev/null
with files "folder,compact,path=$HOME/probe" downloads,compact shelf,compact trash,compact shortcuts,compact link,compact,path=https://example.com app,compact,path=/System/Applications/TextEdit.app "appGroup,compact,label=Tools,paths=/System/Applications/TextEdit.app;/System/Applications/Calculator.app" activeApps,compact
tree 220
P=$(where probe --exact); echo "folder at ${P:-nowhere}"
if [ -n "$P" ]; then
  A=$(count_windows); puppet click $P; sleep 2; puppet windows Perch; shot sheet; tree 220
  [ "$(count_windows)" -gt "$A" ] && pass "a click opens the folder's sheet" || fail "a click opens the folder's sheet"
  [ -n "$(where one.txt)" ] && pass "the sheet shows the files" || fail "the sheet shows the files"
  puppet key esc; sleep 1; [ "$(count_windows)" -le "$A" ] && pass "escape closes the sheet" || fail "escape closes the sheet"
else fail "the folder is on the bar"; fi
open "$HOME/probe"; sleep 2
F=$(AXAPP=com.apple.finder puppet center one.txt --exact 2>/dev/null || true); P=$(where "File Shelf" --exact); echo "file at ${F:-nowhere}, shelf at ${P:-nowhere}"
if [ -n "$F" ] && [ -n "$P" ]; then
  puppet drag $F $P 1.5 0.8; sleep 2; shot shelf; defaults read $D shelf 2>/dev/null | head -5
  defaults read $D shelf >/dev/null 2>&1 && [ -f "$HOME/probe/one.txt" ] && pass "the shelf keeps a file and leaves it where it is" || fail "the shelf keeps a file and leaves it where it is"
  puppet click $P; sleep 1.2; shot shelf-open; [ -n "$(where one.txt)" ] && pass "the shelf lists it" || fail "the shelf lists it"
  puppet key esc; puppet click 400 300; sleep 0.8
fi
F=$(AXAPP=com.apple.finder puppet center two.txt --exact 2>/dev/null || true); P=$(where Trash --exact); echo "file at ${F:-nowhere}, trash at ${P:-nowhere}"
if [ -n "$F" ] && [ -n "$P" ]; then
  puppet drag $F $P 1.5 0.8; sleep 2.5; shot trash
  [ -f "$HOME/probe/two.txt" ] && fail "a file dropped on the Trash goes there" || pass "a file dropped on the Trash goes there"
  [ -f "$HOME/probe/three.txt" ] && pass "and only that one" || fail "and only that one"
fi
# The windows of an app that is open.
open -a TextEdit "$HOME/probe/three.txt"; sleep 3; P=$(where TextEdit --exact); echo "TextEdit at ${P:-nowhere}"
if [ -n "$P" ]; then A=$(count_windows); puppet move $P; sleep 2; puppet windows Perch; shot preview; [ "$(count_windows)" -gt "$A" ] && pass "resting on an open app shows its windows" || fail "resting on an open app shows its windows"; puppet move 400 300; sleep 1; fi
rest "files at rest" 8
osascript -e 'tell application "TextEdit" to quit' >/dev/null 2>&1

section settings
stop; defaults delete $D magnify 2>/dev/null; start "runs for its settings" --run daylight.settings; sleep 1; puppet windows Perch; shot settings; tree 220
if [ -n "$(where General)" ]; then
  pass "the settings open"
  puppet click $(where Behavior); sleep 1.2; shot settings-behavior; P=$(where "Magnify the icon"); echo "magnification at ${P:-nowhere}"; tree 220
  if [ -n "$P" ]; then puppet click $P; sleep 1; fi
  V=$(defaults read $D magnify 2>/dev/null || echo unset); [ "$V" = 0 ] && pass "a switch is saved at once" || fail "a switch is saved at once: $V"
  for name in Appearance Widgets Icons General; do P=$(where "$name"); [ -n "$P" ] && { puppet click $P; sleep 1.5; shot "settings-$name"; }; done
  rest "the settings open" 10
  P=$(where "Use Perch as the dock"); A=$(count_windows); if [ -n "$P" ]; then
    puppet click $P; sleep 1.5; B=$(count_windows); shot dock-off; [ "$B" -lt "$A" ] && pass "its switch takes the dock off the screen" || fail "its switch takes the dock off the screen: $A then $B windows"
    puppet click $P; sleep 1.5; B=$(count_windows); shot dock-on; [ "$B" -ge "$A" ] && pass "its switch brings the dock back" || fail "its switch brings the dock back: $A then $B windows"
  else fail "the dock has its switch in the settings"; fi
  puppet key cmd+w; sleep 1; [ -z "$(where Behavior)" ] && pass "Command-W closes the settings" || fail "Command-W closes the settings"
else fail "the settings open"; fi
defaults delete $D magnify 2>/dev/null

section "menu bar, links, awake"
# From macOS 26 on the system draws the icon, so it is no window of Perch: only its name tells where it is.
# Its own menu has an item "Perch" too, so the role of an icon in the menu bar is asked for.
P=$(puppet ax dev.perch.Perch 4 | sed -nE 's/.*AXMenuExtra desc="Perch" \[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/p' | awk 'NR==1{print int($1+$3/2), int($2+$4/2)}'); echo "item at ${P:-nowhere}"
if [ -n "$P" ]; then
  A=$(count_windows); puppet click $P; sleep 1.5; puppet windows Perch; shot panel; tree 220
  [ "$(count_windows)" -gt "$A" ] && pass "the menu bar icon opens the panel" || fail "the menu bar icon opens the panel"
  puppet click 400 500; sleep 1
else fail "Perch has an icon in the menu bar"; fi
V=$(defaults read $D daylight.settings 2>/dev/null); open "perch://daylight/off?range=Day"; sleep 2.5
N2=$(defaults read $D daylight.settings 2>/dev/null); [ -n "$N2" ] && [ "$N2" != "$V" ] && pass "a perch:// link reaches Daylight" || fail "a perch:// link reaches Daylight"
open "perch://daylight/on?range=Day"; sleep 1
stop; start "runs to keep the Mac awake" --run awake; sleep 1; pmset -g assertions | grep -i perch | head -3
pmset -g assertions | grep -qi perch && pass "Awake holds the Mac awake" || fail "Awake holds the Mac awake"
stop; sleep 1; pmset -g assertions | grep -qi perch && fail "a quit lets go of it" || pass "a quit lets go of it"
start "runs after all features"
