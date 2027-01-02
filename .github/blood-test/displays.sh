# Temporary: read by last.sh, and the last of its files: a second display moves what is on the first. The dock of a second
# display, what happens when it is unplugged, and the tiles of the panel that take files.
V=""; FILES="$HOME/probe/perch-check-far"; TOP=0
read -r EDGE HIGH <<<"$(puppet screens | head -1 | sed -nE 's/^[^(]*\(([^)]*)\).*/\1/p' | awk -F', ' '{ print int($3), int($4) }')"; EDGE=${EDGE:-1920}; HIGH=${HIGH:-1080}
MID=$((EDGE + 720)); FOOT=900; FAR="$EDGE 500 $((EDGE + 1440)) $FOOT"; HOME_BAR="0 $((HIGH - 200)) $EDGE $HIGH"; ROOF="0 0 $EDGE 200"
# part "X1 Y1 X2 Y2" NAME [OPTION...]: the middle of the first thing of Perch with that name in this part of the screens
part() {
  local a b c d; read -r a b c d <<<"$1"; shift
  puppet find "$@" 2>/dev/null | sed -nE 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/p' | awk -v a="$a" -v b="$b" -v c="$c" -v d="$d" '!n { x = int($1 + $3 / 2); y = int($2 + $4 / 2); if ($3 > 0 && x >= a && x <= c && y >= b && y <= d) { print x, y; n = 1 } }'
}
far() { part "$FAR" "$@"; }
home() { part "$HOME_BAR" "$@"; }
# The bars: their windows as left, top, width and height
bars() { box "$(puppet windows Perch | grep '"Perch" layer 20 ')"; }
far_bar() { bars | awk -v e="$EDGE" 'NF == 4 && $1 + $3 / 2 >= e' | head -1; }
home_bar() { bars | awk -v e="$EDGE" 'NF == 4 && $1 + $3 / 2 < e' | head -1; }
far_up() { local y; read -r _ y _ _ <<<"$(far_bar)"; [ "${y:-9999}" -lt $FOOT ]; }
home_up() { local y; read -r _ y _ _ <<<"$(home_bar)"; [ "${y:-9999}" -lt "$HIGH" ]; }
far_away() { ! far_up; }
home_away() { ! home_up; }
# saved EXPRESSION: something of the saved layout. far_tiles SPACE: the kinds of its tiles
saved() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$L" "$1" 2>/dev/null; }
shown() { saved '" ".join([d["spaces"][d["current"]]["id"]] + sorted(d.get("displays", {}).values()))'; }
kinds() { saved "' '.join(t['kind'] for s in d['spaces'] if s['id'] == '$1' for t in s['tiles'])"; }
shows_spaces() { [ "$(shown)" = "$1" ]; }
state() { echo "in front $(puppet front), bars $(bars | tr '\n' ';') Perch has $(count_windows) windows, Spaces $(shown), TextEdit shows $(title_of TextEdit)"; }
# soon SECONDS WHAT TEST...: a PASS as soon as the test is true, else a FAIL with what there is
soon() {
  local end=$((SECONDS + $1 + 1)) what="$2"; shift 2
  while :; do "$@" && { pass "$what"; return 0; }; [ $SECONDS -lt $end ] || break; sleep 0.25; done
  fail "$what: $(state)"; return 1
}
front_is() { [ "$(puppet front)" = "$1" ]; }
running() { pgrep -x "$1" >/dev/null; }
ended() { ! running "$1"; }
titled() { case "$(puppet windows TextEdit)" in *"\"$1"*) return 0;; esac; return 1; }
in_bin() { [ -e "$HOME/.Trash/$1" ] && [ ! -e "$2/$1" ]; }
finder_front() { local i; open -a Finder; for i in $(seq 1 16); do front_is Finder && { sleep 0.3; return 0; }; sleep 0.25; done; fail "Finder comes to the front: $(state)"; return 1; }
# many: remembers the most windows that Perch had at once
many() { local n; n=$(count_windows); [ "$n" -gt "$TOP" ] && TOP=$n; true; }
# look NAME: a picture of the second display
look() { many; perl -e 'alarm 15; exec @ARGV' screencapture -x -D2 "out/$1.png" && sips -Z 1440 "out/$1.png" >/dev/null; }
# marks, then fresh: the windows of Perch that have come since
marks() { MARKS=$(puppet windows Perch | grep -oE ' #[0-9]+ ' | sort -u); }
fresh() { many; puppet windows Perch | grep -vF "$MARKS"; }
# hangs X Y: one of them, larger than a name, is on the second display, over this place of its bar
hangs() { box "$(fresh)" | awk -v e="$EDGE" -v x="$1" -v y="$2" 'NF == 4 && $1 >= e - 20 && $1 <= x && $1 + $3 >= x && $2 < y - 80 && $4 > 120 { n++ } END { exit !n }'; }
none_fresh() { [ "$(fresh | grep -c .)" = 0 ]; }
# files WHERE: a folder with files of this check, alone in Finder, in the lower left of the first display
files() {
  local n; FILES="$HOME/probe/perch-check-$1"; mkdir -p "$FILES"; for n in open bin beside shelf; do echo "words of $n" > "$FILES/perch-check-$1-$n.txt"; done
  close_folders; open "$FILES"; sleep 2; place Finder 60 $((HIGH - 600)) 640 440
}
# file_at NAME: its icon in Finder, which may hide the ending
file_at() { AXAPP=com.apple.finder puppet center "$1" --exact 2>/dev/null || AXAPP=com.apple.finder puppet center "${1%.*}" --exact 2>/dev/null; }
# given PICTURE FILE X Y: drags the file there, holds it for a while, and lets go
given() {
  local f d; f=$(file_at "$2"); [ -n "$f" ] && [ -n "${4:-}" ] || { fail "$2 can be dragged: it is at ${f:-nowhere}, and is to go to ${3:-nowhere}"; return 1; }
  echo "$2 from $f to $3 $4"; puppet drag $f "$3" "$4" 1.5 1.6 & d=$!; sleep 2.9; if [ "$3" -ge "$EDGE" ]; then look "$1"; else shot "$1"; fi; wait $d; sleep 1.5
}
displays() { puppet screens | grep -c .; }
plug() {
  local i; bin/vdisplay 1440 900 > out/vdisplay.txt 2>&1 & V=$!
  for i in $(seq 1 40); do [ "$(displays)" = 2 ] && break; sleep 0.25; done
  [ "$(displays)" = 2 ] || { fail "there is a second display: $(cat out/vdisplay.txt)"; return 1; }
  sleep 1; rooms place right; sleep 2; puppet screens
}
unplug() {
  local i; [ -n "$V" ] || return 0; kill "$V" 2>/dev/null; wait "$V" 2>/dev/null; V=""
  for i in $(seq 1 40); do [ "$(displays)" = 1 ] && return 0; sleep 0.25; done; fail "the second display goes again"
}
tidy() {
  rm -rf "${HOME:?}"/probe/perch-check-* "${HOME:?}"/.Trash/perch-check-* "${SUP:?}/notch.json"
  for k in shelf autohide; do defaults delete $D $k 2>/dev/null; done; true
}

section "two displays: ready"
pgrep -x Perch >/dev/null && { stop || true; }
allow kTCCServiceAccessibility; mkdir -p "$HOME/probe"; tidy; shut TextEdit Preview Calculator "System Settings"; close_folders; puppet move 400 300
swiftc -O -import-objc-header .github/blood-test/VirtualDisplay.h .github/blood-test/vdisplay.swift -o bin/vdisplay 2>&1 | grep -A4 error:
[ -x bin/rooms ] || swiftc -O .github/blood-test/rooms.swift -o bin/rooms 2>&1 | grep -A4 error:
[ -x bin/vdisplay ] && [ -x bin/rooms ] && pass "the tools for a second display are built" || fail "the tools for a second display are built"
[ -s "$L" ] || { start "makes a layout"; stop; }
files far
python3 - "$L" "$FILES" <<'P'
import json, sys
d = json.load(open(sys.argv[1])); one = d["spaces"][0]
def tile(id, kind, size="compact", **more): return dict(id=id, kind=kind, size=size, **more)
def app(id, name): return tile(id, "app", path="/System/Applications/%s.app" % name)
d["spaces"] = [dict(one, id="s-one", pinned=[], tiles=[app("a", "TextEdit"), tile("b", "trash"), tile("c", "downloads")]),
               dict(one, id="s-two", pinned=[], tiles=[app("d", "Calculator"), app("e", "TextEdit"), tile("f", "folder", path=sys.argv[2]), tile("g", "trash"), tile("h", "date", "medium")])]
d["current"] = 0; d["displays"] = {}; json.dump(d, open(sys.argv[1], "w"))
P
start "runs with two Spaces"; sleep 1; BASE=$(count_windows); many; puppet windows Perch

# between A B: a place of the far bar between these two tiles
between() { local x y z; read -r x y <<<"$(far "$1" --exact)"; read -r z _ <<<"$(far "$2" --exact)"; [ -n "$x" ] && [ -n "$z" ] && echo $(((x + z) / 2)) "$y"; }
# click_through WHAT X Y: a click there reaches the page below the bar. The pointer comes from above, as a person's does
click_through() { finder_front || return 1; puppet move $MID 200; puppet click "$2" "$3"; soon 3 "$1" front_is TextEdit; }
# menu_on X Y: opens the menu there. The pointer comes straight down, as a tile that it crosses grows over the gap beside it.
# menu_at X Y: what that menu says, and closes it
menu_on() { puppet move "${1:-$MID}" 300; puppet rclick "${1:-$MID}" "${2:-150}"; sleep 0.8; }
menu_at() { menu_on "$@"; rooms items; puppet key esc; sleep 0.5; }

two_displays() {
  local x y w h g p q n

  section "two displays: a dock on each"
  soon 8 "a second display gets a dock" far_up || { puppet windows Perch; look far-none; return 1; }
  sleep 1; look far; shot far-first; puppet windows Perch; read -r x y w h <<<"$(far_bar)"
  near $((x + w / 2)) $MID && near $((y + h)) $FOOT && pass "it is in the middle of the lower edge" || fail "it is in the middle of the lower edge: $x $y $w $h"
  soon 4 "it is given the Space that is not on the first display" shows_spaces "s-one s-two"
  [ -n "$(far Calculator --exact)" ] && [ -n "$(far Trash --exact)" ] && [ -z "$(far Downloads --exact)" ] && pass "it has the tiles of its Space" || { fail "it has the tiles of its Space"; tree 60; }
  [ -n "$(home Downloads --exact)" ] && [ -z "$(home Calculator --exact)" ] && pass "the first dock keeps its own" || { fail "the first dock keeps its own"; tree 60; }
  p=$(far Trash --exact); puppet move ${p:-$MID 860}; sleep 1.2; look far-pointer
  [ -z "$(far "Space 1")" ] && [ -z "$(far "Add a Space")" ] && pass "it has no row of Spaces above it" || fail "it has no row of Spaces above it: $(far "Space 1")"
  puppet move $MID 300; puppet move $MID 5; sleep 1.5; look far-panel
  [ -n "$(part "$EDGE 0 $((EDGE + 1440)) 200" Widgets --exact)" ] && pass "the panel opens there under the pointer" || fail "the panel opens there under the pointer: $(puppet find Widgets --exact 2>/dev/null | head -2)"
  puppet move $MID 400; sleep 1

  section "two displays: clicks on the second dock"
  page "$HOME/probe/perch-check-page.txt" "under the far bar" $((EDGE + 200)) 250 1040 640
  finder_front; puppet click $(far TextEdit --exact); soon 5 "a click on an app that runs brings it to the front" front_is TextEdit
  read -r x y w h <<<"$(far_bar)"
  click_through "a click beside the bar reaches the app below" $((x + 8)) $((FOOT - 40))
  click_through "a click above the bar reaches the app below" $((x + w / 2)) $((y + 6))
  g=$(between Calculator TextEdit); finder_front; puppet move "${g%% *}" 300; puppet click ${g:-$MID 150}; sleep 1
  [ -n "$g" ] && front_is Finder && pass "a click on the bar itself does not" || fail "a click on the bar itself does not: at ${g:-nowhere}, $(state)"
  puppet click $(far Calculator --exact); soon 10 "a click on an app that does not run opens it" running Calculator; sleep 1; look far-opened
  p=$(far Trash --exact); q=$(home Trash --exact); menu_at $q > out/menu-home.txt; menu_at $p > out/menu-far.txt; cat out/menu-far.txt
  [ -s out/menu-far.txt ] && cmp -s out/menu-home.txt out/menu-far.txt && pass "a right click on a tile opens the menu that the first dock has" || { fail "a right click on a tile opens the menu that the first dock has"; diff out/menu-home.txt out/menu-far.txt; }
  if running Calculator; then
    menu_on $(far Calculator --exact); look far-menu; rooms menu Quit || puppet key esc; soon 8 "Quit in the menu of an app ends it" ended Calculator; shut Calculator
  fi

  section "two displays: the menu of the second bar"
  menu_at $g > out/menu-bar.txt; cat out/menu-bar.txt; n=0
  for p in "Add Widget" "Show Another Space Here" "Edit This Space on the Main Display" "Perch Settings"; do [ "$(grep -cF "$p" out/menu-bar.txt)" -gt 0 ] && n=$((n + 1)); done
  [ $n = 4 ] && pass "a right click on the bar opens its own menu" || fail "a right click on the bar opens its own menu: $n of 4 items"
  p=$(kinds s-one); q=$(kinds s-two); menu_on $g; rooms menu "Add Widget" Clock Digital || puppet key esc esc esc
  added() { [ "$(kinds s-two | tr ' ' '\n' | grep -c digitalClock)" = 1 ] && [ "$(kinds s-two | wc -w)" -gt "$(wc -w <<<"$q")" ] && [ "$(kinds s-one)" = "$p" ]; }
  soon 5 "Add Widget puts one on this dock and not on the first" added; sleep 1; look far-added
  g=$(between Calculator TextEdit); menu_on $g; rooms menu "Show Another" "Space 1" || puppet key esc esc
  if soon 5 "another Space comes here, and the first display takes this one" shows_spaces "s-two s-one"; then
    sleep 1; look far-traded; shot far-traded-first; [ -n "$(far Downloads --exact)" ] && [ -n "$(home Calculator --exact)" ] && pass "both docks show it" || fail "both docks show it: $(state)"
    g=$(between TextEdit Trash); menu_on $g; rooms menu "Edit This Space" || puppet key esc; soon 5 "Edit This Space takes it back to the first display" shows_spaces "s-one s-two"
  fi
  puppet move $MID 400; sleep 1

  section "two displays: full screen"
  # macOS keeps windows like the docks out of a desktop in full screen or shows them over it. Perch's two docks ask for the
  # same, so the second has to do what the first does.
  # filled WIDTH LEFT: a window of TextEdit is as wide as that display and begins where it does
  filled() { box "$(puppet windows TextEdit)" | awk -v w="$1" -v x="$2" 'NF == 4 && $3 >= w && $1 > x - 4 && $1 < x + 4 { n++ } END { exit !n }'; }
  # over_full WIDTH LEFT PICTURE: TextEdit in full screen there, and whether the dock of this display is over it
  over_full() {
    local i
    FULL=none; open -a TextEdit; sleep 1; rooms full TextEdit on; for i in $(seq 1 24); do filled "$@" && break; sleep 0.25; done
    filled "$@" || { fail "TextEdit goes into full screen, so that the docks can be looked at: $(puppet windows TextEdit | tr '\n' ' ')"; return 1; }
    sleep 2; if [ "$2" = 0 ]; then shot "$3"; [ -n "$(home_bar)" ] && FULL=over || FULL=away; else look "$3"; [ -n "$(far_bar)" ] && FULL=over || FULL=away; fi
  }
  out_of_full() { local i; rooms full TextEdit off; for i in $(seq 1 24); do case "$(front_of TextEdit)" in *"1000x500]"*) break;; esac; sleep 0.25; done; sleep 1; }
  place TextEdit 300 200 1000 500; over_full "$EDGE" 0 full-first; n=$FULL; [ $n = none ] || { [ -n "$(far_bar)" ] && pass "the second dock stays while the first display is in full screen" || fail "the second dock stays while the first display is in full screen: $(state)"; }; out_of_full
  place TextEdit $((EDGE + 200)) 250 1000 500; over_full 1440 "$EDGE" full-far; echo "with an app in full screen the first dock is $n, the second $FULL"
  [ "$FULL" != none ] && [ "$n" = "$FULL" ] && pass "over an app in full screen the second dock does what the first does" || fail "over an app in full screen the second dock does what the first does: first $n, second $FULL"
  [ -n "$(home_bar)" ] && pass "the first dock stays while the second display is in full screen" || fail "the first dock stays while the second display is in full screen: $(state)"
  out_of_full; soon 6 "the second dock is there after full screen" far_up; home_up || fail "the first dock is there after full screen: $(state)"

  section "two displays: the card of a tile"
  puppet move $MID 400; sleep 1.5; marks; p=$(far "Week "); read -r x y <<<"$p"; echo "the date is at ${p:-nowhere}"
  if [ -n "$p" ]; then
    puppet move "$x" "$y"; soon 4 "resting on the date opens its card over this dock" hangs "$x" "$y" || puppet windows Perch; look far-card; fresh
    puppet move $MID 300; soon 4 "the card goes with the pointer" none_fresh
  else fail "the date is on the second dock"; tree 60; fi

  section "two displays: files on the second dock"
  n=$(kinds s-two); finder_front; given far-drop-app perch-check-far-open.txt $(far TextEdit --exact) && soon 10 "a file let go on an app is opened with it" titled perch-check-far-open
  finder_front; given far-drop-trash perch-check-far-bin.txt $(far Trash --exact) && soon 6 "a file let go on the Trash goes there" in_bin perch-check-far-bin.txt "$FILES"
  finder_front; given far-drop-gap perch-check-far-beside.txt $(between Calculator TextEdit) && {
    sleep 1; [ -e "$FILES/perch-check-far-beside.txt" ] && ! titled perch-check-far-beside && [ "$(kinds s-two)" = "$n" ] && pass "between the tiles nothing takes it" || fail "between the tiles nothing takes it: $(kinds s-two), $(state)"; }
  puppet move $MID 400; shut TextEdit

  section "two displays: bars that hide"
  stop || fail "quits with two displays"; defaults write $D autohide -bool true; start "starts with two displays"; page "$HOME/probe/perch-check-page.txt" "under the far bar" $((EDGE + 200)) 250 1040 640
  puppet move $MID 400; soon 6 "both bars go below the edge" eval 'far_away && home_away'; sleep 0.5; look hide-far
  click_through "where a bar was, a click reaches the app below" $MID $((FOOT - 30))
  puppet move $MID 600; puppet move $MID $((FOOT - 1)); soon 4 "the second bar comes at the lower edge of its display" far_up; home_away && pass "the first one stays away" || fail "the first one stays away: $(state)"
  puppet move $MID $((FOOT - 30)); sleep 2.5; look hide-far-back; far_up && pass "it stays while the pointer is on it" || fail "it stays while the pointer is on it: $(state)"
  puppet move $MID 400; soon 5 "it goes again with the pointer" far_away
  puppet move $((EDGE / 2)) 600; puppet move $((EDGE / 2)) $((HIGH - 1)); soon 4 "the first bar comes at its own edge" home_up; far_away && pass "the second one stays away" || fail "the second one stays away: $(state)"
  puppet move 400 300; stop || fail "quits with bars that hide"; defaults delete $D autohide; shut TextEdit; start "runs with bars that stay"

  section "two displays: unplugged"
  soon 6 "both docks are there" eval 'far_up && home_up'; n=$(pid); marks; p=$(far perch-check-far --exact); read -r x y <<<"$p"
  if [ -n "$p" ]; then puppet click "$x" "$y"; soon 5 "a click on a folder opens its sheet over this dock" hangs "$x" "$y" || puppet windows Perch; sleep 0.5; look far-sheet
  else fail "the folder is on the second dock"; tree 60; fi
  echo "with the sheet: $(count_windows) windows; with one display there were $BASE"; unplug; sleep 2; puppet windows Perch; shot unplugged
  as_before() { [ "$(count_windows)" -le "$BASE" ] && [ "$(bars | grep -c .)" = 1 ]; }
  soon 6 "its dock and the sheet go with the display" as_before || puppet windows Perch
  [ "$(pid)" = "$n" ] && pass "Perch runs on" || fail "Perch runs on: it was $n and is $(pid)"
  shows_spaces "s-one s-two" && pass "the Space of that display is remembered" || fail "the Space of that display is remembered: $(shown)"
  puppet click $(home TextEdit --exact); soon 10 "the first dock still answers: a click opens the app" running TextEdit; sleep 1; shut TextEdit
  n=$(pid); plug || return 1
  soon 8 "plugged in again, its dock is back" far_up; sleep 1; look plugged; shows_spaces "s-one s-two" && [ -n "$(far Calculator --exact)" ] && pass "it shows its Space again" || fail "it shows its Space again: $(state)"
  unplug; sleep 2; soon 6 "and goes again" as_before; [ "$(pid)" = "$n" ] && [ -n "$n" ] && pass "Perch has run all the time" || fail "Perch has run all the time: it was $n and is $(pid)"
}
if plug; then two_displays; fi; unplug; many
[ "$TOP" -le 16 ] && pass "Perch never had more than 16 windows: $TOP" || fail "Perch never had more than 16 windows: $TOP"
stop || fail "quits after the second display"; shut TextEdit Calculator

section "the panel: its tiles take files"
printf '%s' '[{"id":"n1","kind":"app","size":"compact","path":"/System/Applications/TextEdit.app"},{"id":"n2","kind":"trash","size":"compact"}]' > "$SUP/notch.json"
start "runs with two tiles in the panel"; files panel; AREA=$ROOF
inside() { part "$AREA" "$@"; }
# The key opens the panel and leaves it open until the pointer has come and gone, so a file can be fetched meanwhile.
by_key() {
  local i; puppet move $((EDGE - 200)) $((HIGH / 2)); sleep 1; finder_front; [ -n "$(inside "Open as a window" --exact)" ] || puppet key ctrl+opt+n
  for i in $(seq 1 12); do [ -n "$(inside "Open as a window" --exact)" ] && { sleep 0.7; return 0; }; sleep 0.25; done; fail "the key opens the panel: $(puppet windows Perch | tr '\n' ' ')"; return 1
}
already() { puppet move $((EDGE - 200)) $((HIGH / 2)); finder_front; }
# tiles_take WHERE WORDS READY: the three places of the row, each with a file of its own. READY brings the panel up
tiles_take() {
  local w="$1" p x y; "$3" || return 1; p=$(inside Trash --exact); [ -n "$p" ] && [ -n "$(inside TextEdit --exact)" ] && pass "$2 has an app and the Trash" || { fail "$2 has an app and the Trash: $(puppet find Trash --exact 2>/dev/null | tr '\n' ' ')"; return 1; }
  given "$w-app" "perch-check-$w-open.txt" $(inside TextEdit --exact) && soon 10 "$2 opens a file let go on an app" titled "perch-check-$w-open"; shut TextEdit
  "$3" && given "$w-trash" "perch-check-$w-bin.txt" $(inside Trash --exact) && soon 6 "$2 moves a file let go on its Trash there" in_bin "perch-check-$w-bin.txt" "$FILES"
  "$3" && read -r x y <<<"$(inside Trash --exact)" && given "$w-beside" "perch-check-$w-beside.txt" $((x + 200)) "$y" && {
    sleep 1; [ -e "$FILES/perch-check-$w-beside.txt" ] && ended TextEdit && [ -z "$(inside "perch-check-$w-beside")" ] && pass "beside the tiles $2 takes nothing" || fail "beside the tiles $2 takes nothing: $(state)"; }
}
tiles_take panel "the open panel" by_key
# Over the closed panel a file opens its Shelf.
puppet move $((EDGE - 200)) $((HIGH / 2)); sleep 1.5; finder_front; F=$(file_at perch-check-panel-shelf.txt); X=$((EDGE / 2))
if [ -n "$F" ]; then
  read -r FX FY <<<"$F"; puppet mousedown "$FX" "$FY"; sleep 0.3; for i in 1 2 3 4 5 6 7 8; do puppet mousedrag $((FX + (X - FX) * i / 8)) $((FY + (5 - FY) * i / 8)); sleep 0.05; done
  for i in 6 5 6 5 6; do puppet mousedrag $X $i; sleep 0.25; done; shot panel-shelf; [ -n "$(inside Shelf --exact)" ] && pass "a file held over the closed panel opens it" || fail "a file held over the closed panel opens it: $(puppet windows Perch | tr '\n' ' ')"
  for i in 40 80 110 112; do puppet mousedrag $X $i; sleep 0.2; done; sleep 0.5; puppet mouseup $X 112; soon 5 "its Shelf keeps the file" eval '[ -n "$(inside perch-check-panel-shelf)" ]'; shot panel-shelf-kept
  [ -e "$FILES/perch-check-panel-shelf.txt" ] && pass "the file stays where it is" || fail "the file stays where it is"
else fail "Finder shows the file for the Shelf"; fi

section "the panel as a window: its tiles take files"
files float
if by_key; then
  puppet click $(inside "Open as a window" --exact); sleep 1.5; puppet move $((EDGE - 200)) $((HIGH / 2)); W=$(puppet windows Perch | grep ' 780x168\]' | head -1); echo "${W:-no such window}"; shot float
  if [ -n "$W" ]; then
    pass "the panel opens as a window"; read -r X Y WIDE TALL <<<"$(box "$W")"; AREA="$X $Y $((X + WIDE)) $((Y + TALL))"
    # Finder may not lie below it.
    [ $((Y + TALL)) -gt $((HIGH - 610)) ] && place Finder 60 60 640 $((Y > 400 ? Y - 80 : 320))
    P=$(inside Widgets --exact); [ -n "$P" ] && puppet click $P; sleep 1
    tiles_take float "the panel as a window" already
    P=$(inside Shelf --exact); [ -n "$P" ] && puppet click $P; sleep 1; finder_front
    given float-shelf perch-check-float-shelf.txt $((X + WIDE / 2)) $((Y + 110)) && soon 5 "the Shelf in the window keeps a file" eval '[ -n "$(inside perch-check-float-shelf)" ]'
    P=$(inside "Close this window" --exact); [ -n "$P" ] && puppet click $P; sleep 1; listed ' 780x168\]' && fail "its cross closes the window" || pass "its cross closes the window"
  else fail "the panel opens as a window"; fi
fi
stop || fail "quits at the end"; shut TextEdit; close_folders; tidy; echo "the displays took until minute $((SECONDS / 60))"
