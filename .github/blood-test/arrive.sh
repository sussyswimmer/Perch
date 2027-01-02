# Temporary: read by app.sh before its own sections. How Perch arrives on a Mac: without a license, for the first time,
# for the second time, beside itself, and with a license that has run out. At the end the license is in place again and
# the first run is behind this Mac, as common.sh had left it.
LICENSE="$SUP/license.json"
# soon SECONDS COMMAND...: true as soon as it holds, false when it does not in that time
soon() { local end=$((SECONDS + $1)); shift; until "$@"; do [ $SECONDS -lt $end ] || return 1; sleep 0.2; done; }
unlisted() { ! listed "$@"; }
unseen() { ! seen "$@"; }
ended() { ! pgrep -x Perch >/dev/null; }
# reads KEY VALUE: the settings of Perch say so
reads() { [ "$(defaults read $D "$1" 2>/dev/null)" = "$2" ]; }
# now WHAT SECONDS COMMAND...: a PASS as soon as it holds, and a FAIL with the windows of Perch when it does not
now() { local what="$1"; shift; soon "$@" && pass "$what" || { fail "$what"; puppet windows Perch | head -12; return 1; }; }
press() { puppet clickon "$1" --exact --role AXButton >/dev/null 2>&1 || fail "there is a button $1"; }
# The last words of the license window name the server, and that name stays out of the log. The menus are long and say
# nothing about Perch.
told() { puppet ax $D 14 | grep -v 'Sends the key\|AXMenu' | cut -c1-170 | grep -v '^ *$' | head -"${1:-60}"; }
# reply LINE: what the program prints in a terminal for that word, beside a running Perch or without one
reply() { within 30 "$APP/Contents/MacOS/Perch" "$1" 2>out/reply-err.txt; }
# put_away WHEN: without that, nothing can be given back
put_away() { [ "$(dockkeys)" != "$BEFORE" ] && echo "the system Dock: $(dockkeys)" || fail "the system Dock is put away before $1"; }
# fresh: as on the day Perch was installed, with the license as it is
fresh() { ended || stop; defaults delete $D >/dev/null 2>&1; rm -f "$L"; }
WIDE=$(puppet screens | sed -nE 's/^[^(]*\(([^)]*)\).*/\1/p' | head -1 | awk -F', ' '{ print int($3) "x" int($4) }')
# The film lies over the whole screen, on the level of the menu bar.
plays() { listed " layer 25 alpha .*\[0,0 $WIDE\]"; }

section "without a license"
fresh; rm -f "$LICENSE"; launch
now "without a license its window opens" 30 listed '"Perch License" layer 0 '; sleep 2; shot license; puppet windows Perch; told
MORE=$(puppet windows Perch | grep -v '"Perch License"\| alpha 0 '); [ -z "$MORE" ] && pass "and no dock, notch or icon of Perch" || fail "and no dock, notch or icon of Perch: $MORE"
[ "$(puppet ax $D 4 | grep -c 'AXMenuExtra')" = 0 ] && pass "nothing in the menu bar either" || fail "nothing in the menu bar either"
[ "$(dockkeys)" = "$BEFORE" ] && pass "the system Dock is not touched" || fail "the system Dock is not touched: $(dockkeys)"
[ ! -e "$L" ] && ! defaults read $D didFirstRun >/dev/null 2>&1 && pass "the first start is still to come" || fail "the first start is still to come"
V=$(reply --license-status); [ "$V" = locked ] && pass "--license-status says locked" || { fail "--license-status says locked: $V"; head -5 out/reply-err.txt; }
# waiting: Activate cannot be pressed. Then it is read out as a group, and its words stand in it once more
waiting() { [ "$(puppet find Activate --exact | grep -v AXStaticText | grep -c DISABLED)" = 1 ]; }
waiting && pass "Activate waits for a key" || { fail "Activate waits for a key"; puppet find Activate --exact; }
# Nobody asks the real server with a key that is made up: for this one question its name leads back to this Mac, where
# nobody answers. So the words are those for a Mac without a connection.
HOST=$(sed -nE 's#^pub const ADDRESS: str = "https?://([^/":]+).*#\1#p' Blood/license/server.blood); cp /etc/hosts "$HOME/seat/hosts"
flush() { sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sleep 1; }
printf '127.0.0.1 %s\n::1 %s\n' "${HOST:-none}" "${HOST:-none}" | sudo tee -a /etc/hosts >/dev/null; flush
home() { [ -n "$HOST" ] && python3 -c 'import socket, sys; sys.exit(any(a[4][0] not in ("127.0.0.1", "::1") for a in socket.getaddrinfo(sys.argv[1], 443)))' "$HOST" 2>/dev/null; }
if home; then
  WRONG=PERCH-WRONG-WRONG-WRONG-WRONG; puppet type "$WRONG"; sleep 1
  V=$(puppet value "License key" --exact 2>/dev/null); [ "$V" = "$WRONG" ] && pass "what is typed is in the field at once" || fail "what is typed is in the field at once: '$V'"
  seen Activate --exact --role AXButton && ! waiting && pass "and now Activate can be pressed" || fail "and now Activate can be pressed"
  puppet key return; now "a key that is not confirmed is refused with words" 25 seen "could not reach the license server"; shot license-refused; told 30
  [ ! -e "$LICENSE" ] && ! defaults read $D license.locked >/dev/null 2>&1 && pass "and nothing of it is kept" || fail "and nothing of it is kept"
  listed '"Perch License" layer 0 ' && unlisted '" layer 20 ' && pass "the window stays, and no dock comes" || fail "the window stays, and no dock comes"
else fail "the name of the license server leads back to this Mac, so no key is tried"; fi
sudo cp "$HOME/seat/hosts" /etc/hosts; flush; sed -i '' "/$HOST/d" out/log.txt out/err.txt 2>/dev/null
puppet key cmd+w; now "Command-W ends Perch" 6 ended || { pkill -9 -x Perch; sleep 1; }
[ "$(dockkeys)" = "$BEFORE" ] && pass "the system Dock is as it was" || fail "the system Dock is as it was: $(dockkeys)"

section "the first start"
# The apps of the system Dock as Perch is to take them over, and those on its own bar.
old_dock() { defaults export com.apple.dock - | python3 -c '
import os, plistlib, sys, urllib.parse
out = ["/System/Library/CoreServices/Finder.app"]
for one in plistlib.loads(sys.stdin.buffer.read()).get("persistent-apps") or []:
    url = ((one.get("tile-data") or {}).get("file-data") or {}).get("_CFURLString") or ""
    path = (urllib.parse.unquote(urllib.parse.urlparse(url).path) if "://" in url else url).rstrip("/")
    if path and os.path.exists(path) and path not in out: out.append(path)
if len(out) == 1: out += [p for p in ("/Applications/Safari.app", "/System/Applications/System Settings.app") if os.path.exists(p)]
print("\n".join(out))'; }
on_bar() { python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); print("\n".join(t["path"] for t in d["spaces"][d["current"]]["tiles"] if t["kind"] == "app"))' "$L" 2>/dev/null; }
same_apps() { [ -n "$WANT" ] && [ "$(on_bar)" = "$WANT" ]; }
begins() { [ "$(python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); print(d["spaces"][d["current"]]["tiles"][0]["kind"])' "$L" 2>/dev/null)" = "$1" ]; }
paid; WANT=$(old_dock); launch
if soon 12 plays; then
  # running: the film is there still. A page that stands there at the same time is noted
  T=$SECONDS; EARLY=""
  running() { local w; w=$(puppet windows Perch); [ "$(grep -cE " layer 25 alpha .*\[0,0 $WIDE\]" <<<"$w")" -gt 0 ] || return 1; case "$w" in *'"Welcome to Perch"'*) EARLY=yes;; esac; }
  pass "the film plays over the screen"; sleep 1; shot film; while running && [ $((SECONDS - T)) -lt 14 ]; do sleep 0.2; done
  plays && fail "the film goes by itself" || pass "the film goes by itself"; echo "it was there for about $((SECONDS - T)) s"
  [ -z "$EARLY" ] && pass "no page lies over it" || fail "no page lies over it"
else fail "the film plays over the screen"; puppet windows Perch; fi
if now "then the first page comes" 8 listed '"Welcome to Perch" layer 0 '; then
  unlisted '"Perch License"' && pass "with a license Perch starts straight away" || fail "with a license Perch starts straight away"
  listed '"Perch" layer 20 ' && pass "the dock is there" || fail "the dock is there"
  [ "$(dockkeys)" != "$BEFORE" ] && pass "the system Dock is put away" || fail "the system Dock is put away"
  now "the dock has the apps of the old one" 8 same_apps || { echo "wanted:"; echo "$WANT"; echo "on the bar:"; on_bar; }
  # step NUMBER HEADING
  step() { soon 4 seen "Step $1 of 3" && seen "$2" --exact && pass "page $1 is there: $2" || { fail "page $1 is there: $2"; questions; told 80; }; shot "welcome-$1"; }
  # takes CARD KIND: the card, with Continue, gives the bar these tiles. A tile of KIND is the first of them
  takes() { puppet clickon "$1" --exact >/dev/null || fail "there is a card $1"; sleep 0.6; shot "welcome-${1%% *}"; press Continue; now "$1 is on the bar after Continue" 8 begins "$2"; }
  sleep 1; step 1 "Choose a starting point"; told 90
  unseen Back --exact --role AXButton && pass "the first page has no Back" || fail "the first page has no Back"
  takes "Deep Work" digitalClock; step 2 "Should the dock hide?"
  press Back; step 1 "Choose a starting point"; takes "Listening Room" numeralClock; step 2 "Should the dock hide?"
  [ "$(on_bar)" = "$WANT" ] && pass "the apps stay on the bar all the while" || { fail "the apps stay on the bar all the while"; on_bar; }
  puppet clickon "Hide it until the pointer reaches the bottom edge" --exact >/dev/null; now "the dock is to hide as soon as that is chosen" 5 reads autohide 1
  puppet clickon "Always show the dock" --exact >/dev/null; now "and to stay as soon as that is" 5 reads autohide 0
  puppet key return; soon 3 seen "Step 3 of 3" && pass "Return goes on as Continue does" || { fail "Return goes on as Continue does"; press Continue; }
  step 3 "Perch is ready"; told 90
  press Done; now "Done closes the window" 5 unlisted '"Welcome to Perch"'; sleep 1
  ended && fail "Perch runs on without it" || pass "Perch runs on without it"
  unlisted ' layer 0 ' && pass "and no other window comes" || { fail "and no other window comes"; puppet windows Perch; }
fi
reads didFirstRun 1 && pass "the first run is noted" || fail "the first run is noted"
put_away "the quit"; stop && pass "quits" || fail "quits"; until_same 6 "a quit gives the system Dock back"

section "the second start"
launch; : > out/windows.txt; for i in $(seq 1 25); do puppet windows Perch >> out/windows.txt; sleep 0.25; done; shot second
[ "$(grep -c '" layer 20 ' out/windows.txt)" -gt 0 ] && pass "the dock is there" || fail "the dock is there"
[ "$(grep -c '"Welcome to Perch"' out/windows.txt)" = 0 ] && pass "the pages do not come again" || fail "the pages do not come again"
[ "$(grep -cE " layer 25 alpha .*\[0,0 $WIDE\]" out/windows.txt)" = 0 ] && pass "nor does the film" || fail "nor does the film"
listed '"Perch Settings" layer 0 ' && pass "the settings open, as at every start by hand" || { fail "the settings open, as at every start by hand"; puppet windows Perch; }
puppet key cmd+w; sleep 1

section "beside a running Perch"
P=$(pid); echo "Perch is ${P:-not there}"
stays() { [ -n "$P" ] && [ "$(pgrep -x Perch | tr '\n' ' ')" = "$P " ]; }
V=$(reply --license-status); C=$?; echo "$V"
case "$C $V" in "0 licensed to App Test, key test, receipt good until "*) pass "--license-status is answered";; *) fail "--license-status is answered: $C"; head -5 out/reply-err.txt;; esac
now "and the first Perch stays alone" 4 stays
V=$(reply --switcher-list); C=$?; cut -c1-160 <<<"$V" | head -20
[ $C = 0 ] && [ "$(grep -cE '^(accessibility .*allowed, screen recording|panel [0-9]+x[0-9]+, )' <<<"$V")" = 2 ] && pass "--switcher-list is answered" || { fail "--switcher-list is answered: $C"; head -5 out/reply-err.txt; }
now "and the first Perch stays alone after it" 4 stays
within 15 "$APP/Contents/MacOS/Perch" >/dev/null 2>out/reply-err.txt; C=$?
[ $C = 0 ] && pass "a second copy ends by itself" || { fail "a second copy ends by itself: $C"; head -5 out/reply-err.txt; }
# The one of open -n is there for a moment only, so they are counted without a rest in between.
{ T=$((SECONDS + 6)); while [ $SECONDS -lt $T ]; do pgrep -x Perch | wc -l; done; } > out/copies.txt & count=$!
open -n -a "$APP" && pass "open -n is carried out" || fail "open -n is carried out"
wait $count; echo "at most $(tr -d ' ' < out/copies.txt | sort -n | tail -1) copies in $(grep -c . out/copies.txt) looks"
now "its copy is gone by itself too, and the first stays" 10 stays || for i in $(pgrep -x Perch); do [ "$i" = "$P" ] || kill -9 "$i"; done
listed '" layer 20 ' && pass "the dock of the first is still there" || fail "the dock of the first is still there"
put_away "the end of Perch"; [ -n "$P" ] && kill -9 "$P"; until_same 20 "a Perch that is killed gives the system Dock back"

section "a license that has run out"
# Killed with its helper, Perch leaves the system Dock put away. So only the locked start can give it back.
launch; soon 10 listed '" layer 20 '; sleep 3; kill -9 $(pgrep -f perch-watchdog) $(pid); sleep 3; put_away "the locked start"
paid over; launch; now "its window opens again" 12 listed '"Perch License" layer 0 '; sleep 1; shot license-over; told 30
seen "could not reach the license server for 30 days" && pass "it says why" || fail "it says why"
unlisted '" layer 20 ' && pass "no dock of Perch" || fail "no dock of Perch"
until_same 15 "the system Dock comes back"
press "Quit Perch"; now "Quit Perch ends it" 6 ended || { pkill -9 -x Perch; sleep 1; }
paid

section "what is new, and the update window"
# start closes settings that came by themselves, and says so: here that is a fault.
settled; start "runs as after an update" > out/start.txt; cat out/start.txt
[ "$(grep -c 'came by themselves' out/start.txt)" = 0 ] && unlisted ' layer 0 ' && pass "no window of its own then" || { fail "no window of its own then"; puppet windows Perch; }
# entry LETTERS: the line of the menu of Perch's icon that begins so
entry() {
  local p; p=$(puppet ax $D 4 | sed -nE 's/.*AXMenuExtra desc="Perch" \[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/p' | awk 'NR==1{print int($1+$3/2), int($2+$4/2)}')
  [ -n "$p" ] || { fail "Perch has an icon in the menu bar"; return 1; }
  puppet rclick $p; sleep 1.2; listed ' layer 101 ' || { echo "no menu after a right click, so with Option"; puppet click $p 1 opt; sleep 1.2; }
  listed ' layer 101 ' || { fail "the icon has a menu"; puppet key esc; return 1; }
  shot "icon-menu"; puppet type "$1"; sleep 0.4; puppet key return
}
VERSION=$(defaults read "$APP/Contents/Info" CFBundleShortVersionString)
if entry "What"; then
  now "What's New opens from the menu" 6 listed '"What.s New in Perch" layer 0 '; sleep 2; shot whats-new; told 60
  seen "$VERSION" && seen Done --exact --role AXButton && pass "with the page about $VERSION" || fail "with the page about $VERSION"
  puppet key esc; now "Escape closes it" 4 unlisted '"What.s New in Perch"' || { puppet key cmd+w; sleep 1; }
fi
if entry "Check"; then
  now "the update window opens from the menu" 6 listed '"Perch Update" layer 0 '; soon 25 unseen "Checking for updates"; sleep 1; shot update; told 40
  # The address is asked here too: GitHub may refuse a Mac that shares its address with many others.
  CODE=$(curl -s -m 20 -o /dev/null -w '%{http_code}' "$(sed -nE 's/^pub const LATEST: str = "([^"]+)".*/\1/p' Blood/updates/release.blood)"); echo "GitHub answers with $CODE"
  if seen "Perch is up to date" && seen "Version $VERSION is the newest" && seen OK --exact --role AXButton; then pass "it says that $VERSION is the newest"
  elif seen "is available" && seen "You have $VERSION" && seen Later --exact --role AXButton; then pass "it offers a newer one than $VERSION"
  elif [ "$CODE" != 200 ] && seen "Perch could not check for updates" && seen Close --exact --role AXButton; then pass "it says that GitHub did not answer"
  else fail "it says what GitHub knows"; fi
  # Not with Return, which would install.
  puppet key cmd+w; now "Command-W closes it" 4 unlisted '"Perch Update"'
fi
stop || fail "quits after the windows"
fresh; paid; settled; echo "arrived after $((SECONDS / 60)) minutes"
