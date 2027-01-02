# Temporary: read by app.sh. Every tile on the bar, and what opens from it.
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
# with NAME TILE...: starts again with this bar, and each tile has its frame on it
with() {
  local name="$1" n; shift; stop || fail "quits before $name"; bar "$@"; start "runs with $name"; sleep 4; puppet move 400 300; sleep 1; shot "$name"
  n=$(puppet ax $D 4 | grep -oE '\[[0-9]+,[0-9]+ [0-9]+x63\]' | sort -u | grep -c .); [ "$n" = $# ] && pass "all $n tiles of $name are on the bar" || fail "all tiles of $name are on the bar: $n of $#"
}
# all WHAT NAME...: each of these can be found
all() { local what="$1" one lost=""; shift; for one in "$@"; do seen "$one" || lost="$lost, no $one"; done; [ -z "$lost" ] && pass "$what" || fail "$what$lost"; }
# What opens from a tile is a window of its own kind. Its number alone says nothing, as a help tag is a window too.
card() { listed '"Perch" layer 21 '; }
sheet() { listed '"Perch" layer 19 '; }

section "tiles: time and readings"
with readings dotClock,medium digitalClock,medium numeralClock,compact timeConverter,medium,label=Europe/London date,medium monthGrid,medium daylight,medium monitor,wide cpu,medium ram,medium network,medium disk,medium battery,compact
tree 220
rest "clocks and readings at rest" 8
# A card after a while over the tile, and none once the pointer is gone.
P=$(where "Week "); echo "date at ${P:-nowhere}"
if [ -n "$P" ]; then
  read -r X Y <<<"$P"; card && fail "no card before the pointer comes"; puppet move "$X" "$Y"; sleep 2.5; puppet windows Perch; shot card
  card && pass "resting on the date opens its card" || fail "resting on the date opens its card"
  puppet move 400 300; sleep 1.5; card && { fail "the card goes with the pointer"; puppet windows Perch; } || pass "the card goes with the pointer"
else fail "the date is on the bar"; fi

section "tiles: music, weather, focus"
with living music,medium pomodoro,medium sounds,medium weather,medium toggles,medium screenTime,medium listening,medium focus,medium topMemory,medium topCPU,medium
tree 220
all "music, timer, sounds, switches and times have their words" "Open Music" "Start the timer" "Play Rain" "Keep Awake" "Screen time today" listened "Click to change the length" "Turn on focus"
rest "music, weather and apps at rest" 8
stop; start "runs with the timer" --run pomodoro; T=$(puppet find "24:" 2>/dev/null | head -1); sleep 3; shot pomodoro
[ -n "$T" ] && pass "the timer counts down: $T" || fail "the timer counts down: no 24: to read"; rest "the timer running" 8

section "tiles: files"
mkdir -p "$HOME/probe/Box" "$HOME/Downloads"; rm -f "$HOME/probe/"*.txt; for n in one two three; do echo $n > "$HOME/probe/$n.txt"; echo $n > "$HOME/Downloads/$n.txt"; done
defaults delete $D shelf 2>/dev/null
with files "folder,compact,path=$HOME/probe" downloads,compact shelf,compact trash,compact shortcuts,compact link,compact,path=https://example.com app,compact,path=/System/Applications/TextEdit.app "appGroup,compact,label=Tools,paths=/System/Applications/TextEdit.app;/System/Applications/Calculator.app" activeApps,compact
tree 220
all "what is no app has its name" Shortcuts "Link: example.com" "Tools, 2 apps" "Active apps"
P=$(where probe --exact); echo "folder at ${P:-nowhere}"
if [ -n "$P" ]; then
  sheet && fail "no sheet before the click"; puppet click $P; sleep 2; puppet windows Perch; shot sheet; tree 220
  sheet && pass "a click opens the folder's sheet" || fail "a click opens the folder's sheet"
  [ -n "$(where one.txt)" ] && pass "the sheet shows the files" || fail "the sheet shows the files"
  puppet key esc; sleep 1; sheet && fail "escape closes the sheet" || pass "escape closes the sheet"
else fail "the folder is on the bar"; fi
open "$HOME/probe"; sleep 2
F=$(AXAPP=com.apple.finder puppet center one.txt --exact 2>/dev/null || true); P=$(where "File Shelf" --exact); echo "file at ${F:-nowhere}, shelf at ${P:-nowhere}"
if [ -n "$F" ] && [ -n "$P" ]; then
  puppet drag $F $P 1.5 0.8; echo "front right after the drop: $(puppet front)"; sleep 2; shot shelf; defaults read $D shelf 2>/dev/null | head -5
  defaults read $D shelf >/dev/null 2>&1 && [ -f "$HOME/probe/one.txt" ] && pass "the shelf keeps a file and leaves it where it is" || fail "the shelf keeps a file and leaves it where it is"
  puppet click $P; sleep 1.2; shot shelf-open; [ -n "$(where one.txt)" ] && pass "the shelf lists it" || fail "the shelf lists it"
  puppet key esc; puppet click 400 300; sleep 0.8
else fail "a file and the shelf are there to drop on"; fi
F=$(AXAPP=com.apple.finder puppet center two.txt --exact 2>/dev/null || true); P=$(where Trash --exact); echo "file at ${F:-nowhere}, trash at ${P:-nowhere}"
if [ -n "$F" ] && [ -n "$P" ]; then
  puppet drag $F $P 1.5 0.8; sleep 2.5; shot trash
  [ -f "$HOME/probe/two.txt" ] && fail "a file dropped on the Trash goes there" || pass "a file dropped on the Trash goes there"
  [ -f "$HOME/probe/three.txt" ] && pass "and only that one" || fail "and only that one"
else fail "a file and the Trash are there to drop on"; fi
# The windows of an app that is open.
puppet move 400 300; open -a TextEdit "$HOME/probe/three.txt"; sleep 3; card && fail "no windows are shown before the pointer comes"; P=$(where TextEdit --exact); echo "TextEdit at ${P:-nowhere}"
if [ -n "$P" ]; then puppet move $P; sleep 2; puppet windows Perch; shot preview; card && pass "resting on an open app shows its windows" || fail "resting on an open app shows its windows"; puppet move 400 300; sleep 1; else fail "TextEdit is on the bar"; fi
rest "files at rest" 8
shut TextEdit

section settings
stop; defaults delete $D magnify 2>/dev/null; start "runs for its settings" --run daylight.settings; sleep 1; puppet windows Perch; shot settings; tree 220
if [ -n "$(where General)" ]; then
  pass "the settings open"
  puppet click $(where Behavior); sleep 1.2; shot settings-behavior; P=$(where "Magnify the icon"); echo "magnification at ${P:-nowhere}"; tree 220
  if [ -n "$P" ]; then puppet click $P; sleep 1; fi
  V=$(defaults read $D magnify 2>/dev/null || echo unset); [ "$V" = 0 ] && pass "a switch is saved at once" || fail "a switch is saved at once: $V"
  for name in Appearance Widgets Icons General; do
    P=$(where "$name" --exact --role AXGroup); [ -n "$P" ] && { puppet click $P; sleep 1.5; shot "settings-$name"; }
    [ "$(puppet find "$name" --exact --role AXGroup 2>/dev/null | grep -c ' value="1"')" -gt 0 ] && pass "a click chooses the page $name" || fail "a click chooses the page $name"
  done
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
  puppet click $P; sleep 1.5; puppet windows Perch; shot panel; tree 220
  listed ' layer 101 ' && pass "the menu bar icon opens the panel" || fail "the menu bar icon opens the panel"
  # The settings have the three buttons of every window. The yellow one lays them into the system Dock, and whoever asks
  # for them again gets them back.
  on_screen() { listed '"Perch Settings" layer 0 '; }
  bar_button() { box "$(puppet ax $D 6 | grep -m1 "AXButton/AX$1")" | awk 'NF == 4 { print int($1 + $3 / 2), int($2 + $4 / 2) }'; }
  puppet clickon Settings --exact --role AXButton; sleep 2; shot settings-buttons
  on_screen && pass "the panel opens the settings" || { fail "the panel opens the settings"; puppet windows Perch; }
  B=$(puppet ax $D 6 | grep -cE 'AXButton/AX(Close|Minimize|Zoom|FullScreen)Button'); [ "$B" -ge 3 ] && pass "they have three buttons" || { fail "they have three buttons: $B"; puppet ax $D 3; }
  Y=$(bar_button MinimizeButton); if [ -n "$Y" ]; then
    puppet click $Y; sleep 2; on_screen && fail "the yellow one puts them away" || pass "the yellow one puts them away"
    puppet click $P; sleep 1.5; puppet clickon Settings --exact --role AXButton; sleep 2; shot settings-again
    on_screen && pass "and the panel brings them back" || { fail "and the panel brings them back"; puppet windows Perch; }
  else fail "there is a yellow button"; fi
  puppet key cmd+w; sleep 1; on_screen && fail "Command-W closes them again" || pass "Command-W closes them again"
  puppet click 400 500; sleep 1
else fail "Perch has an icon in the menu bar"; fi
V=$(defaults read $D daylight.settings 2>/dev/null); open "perch://daylight/off?range=Day"; sleep 2.5
N2=$(defaults read $D daylight.settings 2>/dev/null); [ -n "$N2" ] && [ "$N2" != "$V" ] && pass "a perch:// link reaches Daylight" || fail "a perch:// link reaches Daylight"
open "perch://daylight/on?range=Day"; sleep 1
stop; start "runs to keep the Mac awake" --run awake; sleep 1; pmset -g assertions | grep -i perch | head -3
[ "$(pmset -g assertions | grep -ci perch)" -gt 0 ] && pass "Awake holds the Mac awake" || fail "Awake holds the Mac awake"
stop; sleep 1; [ "$(pmset -g assertions | grep -ci perch)" = 0 ] && pass "a quit lets go of it" || fail "a quit lets go of it"
start "runs after all features"
