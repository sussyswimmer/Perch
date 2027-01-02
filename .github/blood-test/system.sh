# Temporary: read by last.sh after common.sh. What Perch changes of macOS and puts back, the keys of its tools and of
# Finder, its taps when several are on, New File, and the tools behind the menu bar icon and the launcher.
HERE="$PWD/.github/blood-test"; P="$HOME/probe/system"; F="$P/two words"; FIX="$SUP/tweaks-restore.sh"; RTF="$P/paste.rtf"

# switch KEY...: switches of Perch, written while it is closed. forget KEY...: as on the day it came
switch() { local k; for k in "$@"; do defaults write $D "$k" -bool true; done; }
forget() { local k; for k in "$@"; do defaults delete $D "$k" >/dev/null 2>&1; done; true; }
# tool_keys JSON: the recorded keys, in the shape in which Perch keeps them
tool_keys() { defaults write $D tools.keys -data "$(printf '%s' "$1" | perl -0777 -ne 'print unpack "H*", $_')"; }
# comes SECONDS WHAT WANTED COMMAND...: a PASS as soon as the command says just that, else a FAIL with what it said last
comes() {
  local end=$((SECONDS + $1 + 1)) what="$2" want="$3" now; shift 3
  while :; do now=$("$@" 2>/dev/null); [ "$now" = "$want" ] && { pass "$what: ${now:-nothing}"; return 0; }; [ $SECONDS -lt $end ] || break; sleep 0.25; done
  fail "$what: ${now:-nothing}, and not ${want:-nothing}"; return 1
}
# stays SECONDS WHAT WANTED COMMAND...: the same answer now and after that time
stays() {
  local wait="$1" what="$2" want="$3" one two; shift 3; one=$("$@" 2>/dev/null); sleep "$wait"; two=$("$@" 2>/dev/null)
  [ "$one" = "$want" ] && [ "$two" = "$want" ] && pass "$what: ${two:-nothing}" || { fail "$what: ${one:-nothing}, then ${two:-nothing}, and not ${want:-nothing}"; return 1; }
}
# told WORDS [SECONDS]: a notice of Perch with them. It stays for some seconds only, so it is looked for at once
told() { local end=$((SECONDS + ${2:-3} + 1)); while [ $SECONDS -lt $end ]; do seen "$1" && { pass "Perch says $1"; return 0; }; sleep 0.1; done; fail "Perch says $1"; return 1; }
runs() { pgrep -x "$1" >/dev/null && echo yes || echo no; }
there() { [ -e "$1" ] && echo yes || echo no; }
shows() { seen "$@" && echo yes || echo no; }
leave() { stop || fail "quits after $1"; }

# The settings window, as in sessions.sh, which another part reads.
settings_box() { box "$(puppet windows Perch | grep '"Perch Settings" layer 0 ' | head -1)"; }
# in_sight NAME ROLE X TOP [WINDOW]: turns the wheel at X from the left of Perch's window until the part with that name
# lies below TOP and above the foot, and prints its middle. A click on a part out of sight would go to what lies there
in_sight() {
  local x y w h cx cy i; read -r x y w h <<<"$(box "$(puppet windows Perch | grep "${5:-\"Perch Settings\" layer 0 }" | head -1)")"; [ -n "${h:-}" ] || { echo "the window is not on the screen" >&2; return 1; }
  for i in 0 1 2 3 4 5 6; do
    if [ -n "$2" ]; then read -r cx cy <<<"$(where "$1" --exact --role "$2")"; elif [ -n "${5:-}" ]; then read -r cx cy <<<"$(where "$1")"; else read -r cx cy <<<"$(where "$1" --exact)"; fi
    [ -n "${cy:-}" ] || { echo "there is no $1" >&2; return 1; }
    [ "$cy" -ge $((y + $4)) ] && [ "$cy" -le $((y + h - 30)) ] && { echo "$cx $cy"; return 0; }
    puppet scroll $((x + $3)) $((y + h / 2)) $((y + h / 2 - cy)); sleep 0.8
  done
  echo "the wheel does not bring $1 into sight" >&2; return 1
}
picked() { [ "$(puppet find "$1" --exact --role AXGroup 2>/dev/null | grep -c ' value="1"')" -gt 0 ]; }
pane() {
  local c; picked "$1" && return 0
  c=$(in_sight "$1" AXGroup 120 105) || { fail "the settings have the page $1"; return 1; }
  puppet click $c; sleep 1.5; picked "$1" || { fail "a click on $1 chooses it"; return 1; }
}
pane_says() {
  puppet ax $D 24 | perl -ne 'BEGIN { $x = shift } $on = /"Perch Settings"/ if /^\S/; next unless $on && /^ +AX(.*) \[(-?\d+),/ && $2 >= $x + 240; $t = $1; print "$1 | " if $t =~ /^(?:StaticText|Button|CheckBox|PopUpButton|Slider|TextField|Image|Group)\S*(?: (?:desc|value)=| )"([^"]+)"/' "$(settings_box | cut -d' ' -f1)"
}
# turned ROW: 1 or 0, as the page shows that switch. turn ROW on|off: clicks it
turned() { puppet value "$1" --role AXCheckBox --exact; }
turn() {
  local c want=0; [ "$2" = on ] && want=1
  c=$(in_sight "$1" AXCheckBox 540 128) || { fail "the page has the switch $1"; return 1; }
  [ "$(turned "$1")" = $want ] && { fail "the switch $1 is not $2 before the click"; return 1; }
  puppet click $c; comes 3 "a click turns $2 $1" $want turned "$1"
}

section "system: ready"
mkdir -p "$F/box"; puppet key esc; pgrep -x Perch >/dev/null && { stop || true; }; rm -f "$FIX"; shut TextEdit Preview; close_folders
if [ ! -s "$L" ]; then start "starts for the first time"; [ -s "$L" ] && pass "the first start writes the layout" || fail "the first start writes the layout"; leave "the first start"; fi
allow kTCCServiceAccessibility
# The leave to ask Finder for things stands in the list of the person, not of the Mac.
sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, csreq, policy_id, indirect_object_identifier_type, indirect_object_identifier, indirect_object_code_identity, flags, last_modified) VALUES ('kTCCServiceAppleEvents', '$D', 0, 2, 3, 1, NULL, NULL, 0, 'com.apple.finder', NULL, 0, $(date +%s));" && echo "allowed: to ask Finder" || echo "not allowed: to ask Finder"
[ -x bin/taps ] || swiftc -O "$HERE/taps.swift" -o bin/taps 2>&1 | grep -A4 error:; [ -x bin/taps ] || fail "the tool that lists event taps is built"
sys() { python3 "$HERE/system.py" "$@"; }

# What the keeper of the settings has a hand in: three settings, and the map of the keys.
# one DOMAIN KEY [-currentHost]: the kind and the value of a setting of macOS, or "not set"
one() { local v k; v=$(defaults ${3:-} read "$1" "$2" 2>/dev/null) || { echo "not set"; return 0; }; k=$(defaults ${3:-} read-type "$1" "$2" 2>/dev/null); echo "${k#Type is } $v"; }
CLIP="Keep the clipboard off other devices"; DRAG="Dragged text never makes a clipping file"; EDIT="TextEdit opens a blank document"
clip() { one com.apple.coreservices.useractivityd ClipboardSharingEnabled -currentHost; }
drag() { one NSGlobalDomain NSDragAndDropTextDelay; }
edit() { one com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile; }
three() { echo "clipboard $(clip), drag $(drag), TextEdit $(edit)"; }
WERE="clipboard not set, drag not set, TextEdit boolean 1"; OURS="clipboard boolean 0, drag integer -1, TextEdit boolean 0"
helpers() { pgrep -f perch-tweaks-watchdog | grep -c .; }
kill_perch() { [ "$(runs Perch)" = yes ] || fail "Perch runs until it is killed"; pkill -9 -x Perch; }
CAPS=30064771129; F18=30064771181; F19=30064771182; F20=30064771183; CTRL=30064771296; SUPER="One key for ⌃⌥⇧⌘"
# keymap FROM TO...: sets the map of the keys by hand, or takes it away
keymap() { local s=""; while [ $# -gt 1 ]; do s="$s${s:+,}{\"HIDKeyboardModifierMappingSrc\":$1,\"HIDKeyboardModifierMappingDst\":$2}"; shift 2; done; hidutil property --set "{\"UserKeyMapping\":[$s]}" >/dev/null 2>&1; }

section "system: nothing is on"
forget files.noUniversalClipboard system.noTextClippings apps.textEditBlank keys.super keys.superKey tools.keys; keymap
# Between the first look and the second only the Dock starts anew, which then writes things of its own.
sys snap out/one.json; killall Dock; sleep 5; sys snap out/two.json; start "runs with nothing on"; sleep 3; sys snap out/three.json
comes 0 "while Perch runs, only the hiding of the Dock differs in the settings of macOS" nothing sys diff out/one.json out/two.json out/three.json autohide autohide-delay orientation
comes 0 "Perch keeps no script for settings" no there "$FIX"; comes 0 "and no helper for them" 0 helpers; comes 0 "no key is changed to another" empty sys map
echo "what waits for the keyboard: $(taps "$(pid)")"
leave "nothing was on"; until_same 15 "the system Dock has its values again"; sleep 2; sys snap out/four.json
comes 0 "after quitting, the settings of macOS are as they were" nothing sys diff out/one.json out/two.json out/four.json
comes 0 "and no script is left" no there "$FIX"; rm -f out/one.json out/two.json out/three.json out/four.json

section "system: the pages"
defaults write com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile -bool true; defaults delete NSGlobalDomain NSDragAndDropTextDelay 2>/dev/null
defaults -currentHost delete com.apple.coreservices.useractivityd ClipboardSharingEnabled 2>/dev/null; comes 0 "the three settings as the clicks will find them" "$WERE" three
start "runs for the pages" --run daylight.settings; sleep 1
while IFS='|' read -r -u 3 name words; do
  pane "$name" || continue
  read -r X Y W H <<<"$(settings_box)"; puppet move $((X + W - 60)) $((Y + 40)); sleep 0.5; shot "page-${name%% *}"; T=$(pane_says); LACK=""
  while [ -n "$words" ]; do case "$T" in *"${words%%;*}"*) ;; *) LACK="$LACK, ${words%%;*}";; esac; case "$words" in *";"*) words=${words#*;};; *) words="";; esac; done
  [ -z "$LACK" ] && pass "the page $name has its rows" || { fail "the page $name has its rows, and not without${LACK#,}"; echo "it says: $(cut -c1-1500 <<<"$T")"; }
  puppet scroll $((X + 540)) $((Y + H / 2)) -6000; sleep 1; shot "page-${name%% *}-foot"; puppet scroll $((X + 540)) $((Y + H / 2)) 6000; sleep 0.5
done 3<<'P'
Tools|Paste as plain text;Take tracking out of copied links;Empty the clipboard after a while;Key for the color picker;Key for the camera mirror;Keep Awake holds the display on;Keep the clipboard off other devices
Sound|Mute the microphone while typing;Keep Music closed;Media keys go to a chosen player;Lower a loud volume after waking
Finder|⌘X cuts files, ⌘V moves them;Add New File to Finder's menu;Return opens, ⇧Return renames;F2 renames in Finder;Delete moves to the Trash;Delete goes back a folder;Esc goes up a folder;⌘V with a picture or text makes a file;⇧⌘T reopens a closed window;⌘Q closes Finder's windows
Mouse & Keyboard|One key for ⌃⌥⇧⌘;Hold ⌘Q to quit;Hold ⌘W to close;Press ⌘Q or ⌘W twice instead of holding;Ignore a key that repeats by itself;Ignore double clicks from a worn button;Caps Lock reacts at once
Apps & System|Quit or hide apps left unused;Dragged text never makes a clipping file;Delete goes back in Safari;TextEdit opens a blank document
P

section "system: three settings of macOS"
turn_three() { pane Tools; turn "$CLIP" "$1"; pane "Apps & System"; turn "$DRAG" "$1"; turn "$EDIT" "$1"; }
turn_three on; comes 4 "switched on, macOS has what Perch writes" "$OURS" three; shot settings-held
V=$(head -1 "$FIX" 2>/dev/null); [ "$V" = "# $(pid)" ] && pass "the script that puts them back names this Perch" || fail "the script that puts them back names this Perch: ${V:-no script}"
comes 3 "a helper waits for its end" 1 helpers
turn_three off; comes 4 "switched off, everything is as before, also what was not set" "$WERE" three || ls -la "$HOME/Library/Preferences/com.apple.TextEdit.plist" "$HOME/Library/Containers/com.apple.TextEdit/Data/Library/Preferences"
comes 2 "the script is gone" no there "$FIX"; comes 6 "and the helper" 0 helpers
turn_three on; comes 4 "switched on again" "$OURS" three; leave "the three switches were on"
comes 1 "quitting puts them back" "$WERE" three; comes 2 "and leaves no script" no there "$FIX"
start "runs with the three switches on" --run daylight.settings; comes 5 "the next start writes them again" "$OURS" three
pane Tools; comes 1 "and the page shows $CLIP" 1 turned "$CLIP"; pane "Apps & System"; comes 1 "and $DRAG" 1 turned "$DRAG"; comes 1 "and $EDIT" 1 turned "$EDIT"
kill_perch; comes 12 "killed, its helper puts them back" "$WERE" three; comes 3 "the script is gone after that" no there "$FIX"; comes 5 "and the helper too" 0 helpers; until_same 15 "the system Dock comes back after a kill too"
start "starts after a kill"; comes 5 "the switches are on, so the values are written again" "$OURS" three
# What someone changes while Perch holds it is theirs from then on.
defaults write NSGlobalDomain NSDragAndDropTextDelay -float 0.5; kill_perch
comes 12 "killed, and a value that was changed meanwhile stays" "clipboard not set, drag float 0.5, TextEdit boolean 1" three
start "starts after the second kill" --run daylight.settings; comes 5 "the switch is on, so the value is written" "integer -1" drag
defaults write NSGlobalDomain NSDragAndDropTextDelay -float 0.7; pane "Apps & System"; turn "$DRAG" off; stays 2 "switched off, a value that was changed meanwhile stays" "float 0.7" drag
# As after a loss of power: no helper ran, and the switch is off at the next start.
pkill -9 -f perch-tweaks-watchdog; kill_perch; forget files.noUniversalClipboard; stays 5 "without its helper the value is left behind" "boolean 0" clip
start "starts after the loss"; comes 5 "the next start puts back what was left behind" "not set" clip; comes 1 "and keeps what is still switched on" "boolean 0" edit
leave "the loss"; comes 1 "at the end only the value of the person differs" "clipboard not set, drag float 0.7, TextEdit boolean 1" three
forget system.noTextClippings apps.textEditBlank; defaults delete NSGlobalDomain NSDragAndDropTextDelay; defaults delete com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile

section "system: Caps Lock"
keymap $F19 $F20; [ "$(sys map)" = "f19>f20" ] && MAPS=yes || { MAPS=no; fail "this macOS lets a program change keys, so nothing of Caps Lock can be seen: $(hidutil property --set '{"UserKeyMapping":[]}' 2>&1 | head -2)"; }; keymap
if [ $MAPS = yes ]; then
  start "runs for Caps Lock" --run daylight.settings; pane "Mouse & Keyboard"; turn "$SUPER" on; comes 4 "switched on, Caps Lock is another key" "caps>f18" sys map; shot caps-lock
  turn "$SUPER" off; comes 4 "switched off, it is itself again" empty sys map
  turn "$SUPER" on; comes 4 "on again" "caps>f18" sys map; leave "Caps Lock was changed"; comes 1 "quitting gives Caps Lock back" empty sys map
  start "runs with the switch on" --run daylight.settings; comes 5 "the next start changes it again" "caps>f18" sys map; pane "Mouse & Keyboard"; comes 1 "and the page shows the switch" 1 turned "$SUPER"
  kill_perch; comes 12 "killed, its helper gives Caps Lock back" empty sys map; comes 5 "and no helper is left" 0 helpers
  # A Mac that starts anew has no map, while Perch has noted that it made one.
  start "starts after the kill"; comes 5 "on again after a kill" "caps>f18" sys map; pkill -9 -f perch-tweaks-watchdog; kill_perch; sleep 1; keymap; comes 1 "the map is lost" empty sys map
  start "starts after the map was lost" --run daylight.settings; comes 5 "a lost map is made again" "caps>f18" sys map
  # Another tool puts a key of its own beside the one of Perch.
  keymap $CAPS $F18 $F19 $F20; pane "Mouse & Keyboard"; turn "$SUPER" off; comes 4 "switched off, only the key of Perch goes" "f19>f20" sys map
  keymap; turn "$SUPER" on; comes 4 "switched on once more" "caps>f18" sys map; keymap $CAPS $F18 $F19 $F20; kill_perch; comes 12 "killed, only the key of Perch goes" "f19>f20" sys map
  # Caps Lock belongs to another tool already.
  keymap $CAPS $CTRL; start "starts with Caps Lock taken" --run daylight.settings; stays 2 "what another tool made of Caps Lock stays" "caps>left-ctrl" sys map
  pane "Mouse & Keyboard"; comes 2 "and the page says so" yes shows "Another tool has already remapped keys on this Mac" || pane_says | cut -c1-900; in_sight "$SUPER" AXCheckBox 540 128 >/dev/null; shot caps-lock-taken
  leave "Caps Lock was taken"; comes 1 "and it stays after quitting" "caps>left-ctrl" sys map; keymap
fi; forget keys.super

section "system: the keys of the tools"
# page_has: how often the words stand on the saved page, and whether they kept their size. press_on_page KEY: empties the
# page, presses it, saves
page_has() { echo "$(textutil -convert txt -stdout "$RTF" | grep -o 'bold words' | grep -c .) $(grep -q 'fs48' "$RTF" && echo large || echo plain)"; }
press_on_page() { puppet click 700 480; puppet key cmd+a delete; sleep 0.3; puppet key "$1"; sleep 1.2; puppet key cmd+s; sleep 1; }
rich() { osascript -l JavaScript -e 'ObjC.import("AppKit"); var p = $.NSPasteboard.generalPasteboard; p.clearContents; p.setStringForType("bold words", "public.utf8-plain-text"); p.setStringForType("{\\rtf1\\ansi{\\fonttbl\\f0 Helvetica-Bold;}\\f0\\fs48 bold words}", "public.rtf")' >/dev/null; }
large() { [ "$(pbpaste -Prefer rtf | grep -c fs48)" -gt 0 ] && echo yes || echo no; }
# A click on the white page while the color picker waits puts a white on the clipboard. Otherwise the word stays there
white() { pbpaste | grep -cE '^#F[0-9A-F]F[0-9A-F]F[0-9A-F]$'; }
look_for() { printf before | pbcopy; puppet move 690 470; "$@"; sleep 1.3; }
text_page() { shut TextEdit; page "$RTF" '{\rtf1\ansi{\fonttbl\f0\fswiss Helvetica;}\f0\fs24 start}' 300 200 800 500; }
PLAIN='{"keys":{"pastePlain":{"code":35,"mods":6400}}}'
start "runs for the keys" --run daylight.settings; pane Tools; turn "Paste as plain text" on
if C=$(in_sight "Shortcut ⌥⇧⌘V" "" 540 128); then puppet click $C; sleep 0.6; shot recorder; puppet key ctrl+opt+cmd+p; sleep 0.6; else fail "the page shows the key that pastes plain text"; fi
comes 2 "a recorded key is kept" "$PLAIN" sys keys; comes 1 "and the page shows it" yes shows "Shortcut ⌃⌥⌘P" --exact
turn "Key for the color picker" on; puppet key cmd+w; text_page; rich; comes 1 "the clipboard has large words" yes large
press_on_page ctrl+opt+cmd+p; comes 1 "the recorded key pastes once and plain" "1 plain" page_has; comes 1 "the clipboard keeps its look" yes large; shot pasted-plain
press_on_page cmd+v; comes 1 "while ⌘V keeps the size" "1 large" page_has; puppet key cmd+a delete cmd+s; sleep 0.5
look_for puppet key ctrl+opt+cmd+c; shot color-picker; puppet click 700 480; told Copied 2; comes 2 "the key for colors and a click copy the color" 1 white; echo "the color: $(pbpaste | cut -c1-20)"
look_for puppet key ctrl+opt+cmd+c; puppet key esc; sleep 0.5; puppet click 700 480; stays 1 "Escape ends the color picker" before pbpaste
comes 0 "the recorded keys are as they were" "$PLAIN" sys keys; leave "the keys"
# The window ring would listen to the same key.
switch keys.super; defaults write $D keys.superKey rightOption; defaults write $D ring.enabled -bool false; tool_keys '{"keys":{"color":{"code":8,"mods":6912}}}'
start "runs with one key for four"; comes 0 "the right Option key needs no map" empty sys map; text_page
look_for puppet hold ropt -- c; puppet click 700 480; comes 3 "the right Option key with C is ⌃⌥⇧⌘C" 1 white
rich; press_on_page opt+shift+cmd+v; comes 1 "the key as Perch brings it pastes once and plain" "1 plain" page_has; puppet key cmd+a delete cmd+s
leave "the key for four"; forget keys.super keys.superKey files.pastePlain tools.colorKey; tool_keys "$PLAIN"
start "runs with the keys off"; text_page; rich; press_on_page ctrl+opt+cmd+p; comes 0 "switched off, the key for plain text does nothing" "0 plain" page_has
look_for puppet key ctrl+opt+cmd+c; puppet click 700 480; stays 1 "switched off, the key for colors does nothing" before pbpaste
look_for puppet hold ropt -- c; puppet click 700 480; stays 1 "switched off, the right Option key is itself" before pbpaste
leave "the keys were off"; forget tools.keys ring.enabled; shut TextEdit

section "system: Finder as macOS has it"
fdo() { within 20 osascript -e "tell application \"Finder\" to $1" 2>/dev/null; }
# folder PATH: one more window with it, in front, as a list
folder() { within 20 osascript -e 'tell application "Finder"' -e activate -e "open (POSIX file \"$1\" as alias)" -e 'set bounds of front window to {300, 120, 1300, 700}' -e 'set current view of front window to list view' -e 'end tell' >/dev/null 2>&1 || fail "Finder opens $1"; sleep 1; }
choose() { fdo "select (POSIX file \"$1\" as alias)" >/dev/null || echo "Finder does not choose ${1##*/}"; sleep 0.5; }
at_folder() { local p; p=$(fdo 'get POSIX path of (target of front Finder window as alias)'); p=${p%/}; echo "${p##*/}"; }
folders() { fdo 'count Finder windows'; }
chosen() { fdo 'count (selection as list)'; }
has() { (cd "$F" && LC_ALL=C ls -1 | tr '\n' ' ' | sed 's/ $//'); }
# fill [NAME...]: the folder anew, with these files and another folder in it
fill() { chmod 755 "$F" 2>/dev/null; rm -rf "${F:?}"; mkdir -p "$F/box"; local n; for n in "$@"; do echo "$n" > "$F/$n.txt"; done; }
in_front() { puppet front; }
finder_window() { [ -n "$(front_of Finder)" ] && echo yes || echo no; }
fill alpha beta gamma; printf 'words for a file' | pbcopy; start "runs with Finder's keys off"; folder "$F"; FINDER=$(pgrep -x Finder)
choose "$F/alpha.txt"; puppet key return; sleep 0.8; puppet type omega; puppet key return; comes 3 "Return renames" "beta.txt box gamma.txt omega.txt" has
choose "$F/beta.txt"; puppet key f2; sleep 0.8; puppet type zz; puppet key return esc; sleep 0.5; comes 0 "F2 does nothing" "beta.txt box gamma.txt omega.txt" has
choose "$F/beta.txt"; puppet key delete; sleep 0.5; puppet key esc; sleep 0.5; comes 0 "Delete keeps the file" "beta.txt box gamma.txt omega.txt" has; comes 0 "Delete and Escape stay in the folder" "two words" at_folder
puppet key cmd+v; sleep 1; comes 0 "⌘V makes no file of words" "beta.txt box gamma.txt omega.txt" has; puppet key cmd+q; sleep 1; comes 0 "⌘Q leaves the window" 1 folders
puppet key ctrl+opt+cmd+f; stays 1 "the key for Finder does nothing" yes finder_window; close_folders; leave "Finder's keys were off"

section "system: Finder with the keys of Perch"
KEYS="finder.returnOpens finder.deleteTrash finder.escUp files.renameKey finder.cut finder.pasteAsFile finder.reopenTab finder.quitCloses finder.middleClick finder.invert finder.moveCopy finder.visor finder.terminalVisor"
ONCE="perch-probe-$$"; fill alpha beta gamma "$ONCE"; switch $KEYS; start "runs with Finder's keys"; folder "$F"; taps "$(pid)"
choose "$F/box"; puppet key return; comes 4 "Return opens" box at_folder; puppet key esc; comes 4 "Escape goes up" "two words" at_folder
choose "$F/alpha.txt"; puppet key shift+return; sleep 0.8; puppet type omega; puppet key return; comes 3 "⇧Return renames, and the Return at its end is a plain one" yes there "$F/omega.txt"
choose "$F/beta.txt"; puppet key f2; sleep 0.8; puppet type sigmas; puppet key delete return; comes 3 "F2 renames, and Delete in the name takes a letter" yes there "$F/sigma.txt"; comes 0 "the folder is still the same" "two words" at_folder
choose "$F/$ONCE.txt"; puppet key delete; comes 4 "Delete moves to the Trash" no there "$F/$ONCE.txt"; comes 1 "where the file is" yes there "$HOME/.Trash/$ONCE.txt"; rm -f "$HOME/.Trash/${ONCE:?}.txt"
choose "$F/gamma.txt"; puppet key cmd+x; told "Cut 1 item"; comes 0 "⌘X alone moves nothing" yes there "$F/gamma.txt"; choose "$F/box"; puppet key return; comes 4 "the other folder is open" box at_folder
puppet key cmd+v; comes 5 "⌘V moves the file there" yes there "$F/box/gamma.txt"; comes 2 "and not only copies it" no there "$F/gamma.txt"
printf 'words for a file' | pbcopy; puppet key cmd+v; comes 5 "⌘V makes a file of words" "words for a file" cat "$F/box/Pasted Text.txt"; puppet key esc esc; fdo 'set selection to {}' >/dev/null; [ "$(at_folder)" = box ] && puppet key esc
folder "$F"; screencapture -x -c -R 0,0,40,40; puppet key cmd+v; comes 5 "⌘V makes a file of a picture" yes there "$F/Pasted Image.png"; shot finder-pasted
choose "$F/omega.txt"; puppet key ctrl+opt+cmd+a; comes 3 "the other way round: all but the chosen file" "$(($(ls "$F" | grep -c .) - 1))" chosen
# Copying to a folder that is asked for, in the panel of macOS.
choose "$F/omega.txt"; puppet key ctrl+opt+shift+c; sleep 2; shot finder-copy-to; printf '%s' "$F/box" | pbcopy; puppet key cmd+shift+g; sleep 1.5; puppet key cmd+a cmd+v; sleep 1.2; puppet key return; sleep 1.5; puppet key return
told "Copied 1 item" 4; comes 2 "the key to copy puts a copy there" yes there "$F/box/omega.txt"; comes 0 "and the file stays" yes there "$F/omega.txt"
fdo activate; fdo 'set selection to {}' >/dev/null; sleep 0.5; puppet key ctrl+opt+shift+m; told "Nothing is selected in Finder" || puppet key esc esc
N=$(folders); for S in Applications Downloads Documents; do M=$(AXAPP=com.apple.finder puppet center "$S" --exact --role AXStaticText 2>/dev/null) && break; done; echo "$S in the sidebar at ${M:-nowhere}, $N windows"
if [ -n "${M:-}" ]; then puppet mclick $M; comes 4 "a middle click in the sidebar opens a tab" $((${N:-0} + 1)) folders; else fail "Finder has a sidebar for a middle click"; fi
close_folders; sleep 2; folder "$F"; sleep 2; folder "$F/box"; sleep 3; N=$(folders); puppet key cmd+w; sleep 3; comes 0 "⌘W closes a window" $((${N:-0} - 1)) folders
puppet key cmd+shift+t; comes 5 "⇧⌘T opens it again" "$N" folders; comes 2 "with its folder" box at_folder
# With another app behind it, as macOS keeps the last one in front.
page "$P/behind.txt" behind; fdo activate; sleep 1; puppet key ctrl+opt+cmd+f; comes 3 "a key puts Finder away" no finder_window; comes 1 "and the app behind it is in front" TextEdit in_front
puppet key ctrl+opt+cmd+f; comes 4 "and shows it again" Finder in_front; comes 1 "with its window" yes finder_window; puppet key 'ctrl+opt+cmd+`'; comes 8 "a key shows Terminal" Terminal in_front; pkill -x Terminal; sleep 1
fdo activate; sleep 0.5; puppet key cmd+q; comes 4 "⌘Q closes all windows of Finder" 0 folders; comes 0 "and Finder runs on" "$FINDER" pgrep -x Finder
leave "Finder's keys"; forget $KEYS; close_folders; shut TextEdit

section "system: several taps at once"
HEAR="keys.quitHold keys.closeHold keys.super ring.enabled finder.returnOpens finder.deleteBack finder.escUp files.renameKey mouse.clickFilter"
# hearing WHEN: every tap is there and on. macOS switches one off when its answer comes too late
hearing() { local t; t=$(taps "$(pid)"); [ "$(grep -o ', on, events' <<<"$t" | grep -c .)" -gt 0 ] && [ "$(grep -o ', off, events' <<<"$t" | grep -c .)" = 0 ] && pass "every tap hears $1: $t" || fail "every tap hears $1: $t"; }
# sign: whether the small sign of a held key is there. It goes with the key, so the key has to stay down meanwhile
sign() { local i; for i in 1 2 3 4; do listed ' 380x64\]' && { echo yes; return; }; sleep 0.1; done; echo no; }
# held KEY SECONDS: that key with ⌘, held down
held() { puppet down cmd; puppet down "$1" cmd; sleep "$2"; puppet up "$1" cmd; puppet up cmd; }
HALF=$(puppet screens | sed -nE 's/^[^(]*\(([^)]*)\).*/\1/p' | head -1 | awk -F', ' '{ print int($3 / 2) }')
# TextEdit may write the first letter as a capital.
typed() { AXAPP=com.apple.TextEdit puppet value quick --role AXTextArea | tr '[:upper:]' '[:lower:]'; }
text_window() { [ -n "$(front_of TextEdit)" ] && echo yes || echo no; }
all_together() {
  local x y w h v; page "$P/hold.txt" "hold " 300 200 800 500
  puppet down cmd; puppet down q cmd; v=$(sign); puppet up q cmd; puppet up cmd; comes 0 "$1: ⌘Q shows a sign while it is held" yes echo "$v"; sleep 1; comes 0 "$1: ⌘Q for a moment does not quit" yes runs TextEdit
  puppet key cmd+w; sleep 1; comes 0 "$1: ⌘W for a moment does not close" yes text_window
  puppet hold ropt -- 0.7 left 0.3; sleep 1; read -r x y w h <<<"$(box "$(front_of TextEdit)")"; near "${x:-}" 0 && near "$(((${w:-0} - ${HALF:-960}) / 20))" 0 && pass "$1: the ring hears the right Option key: $x $y $w $h" || fail "$1: the ring hears the right Option key: $(front_of TextEdit)"
  held w 2.2; sleep 0.5; comes 1 "$1: ⌘W held closes" no text_window
  [ "$(folders)" = 0 ] && folder "$F"; fdo activate; fdo "set target of front Finder window to (POSIX file \"$F\" as alias)" >/dev/null; choose "$F/box"; puppet key return; comes 4 "$1: Return opens in Finder" box at_folder; puppet key delete; comes 4 "$1: Delete goes back" "two words" at_folder
  puppet key esc; comes 4 "$1: Escape goes up" system at_folder
}
fill alpha; switch $HEAR; defaults write $D keys.holdTime -float 1.5; start "runs with many taps"; folder "$F"; hearing "at first"; all_together first; hearing "after that"
# Typing much and fast is what makes a slow answer come too late.
FOX="the quick brown fox jumps over the lazy dog, and then it does the same once more without any pause"
page "$P/typing.txt" "" 300 200 800 500; puppet type "$FOX"; comes 3 "all that was typed has come" "$FOX" typed
puppet down cmd; puppet down q cmd; shot hold-sign; sleep 1.8; puppet up q cmd; puppet up cmd; comes 3 "⌘Q held quits" no runs TextEdit; shut TextEdit
all_together second; hearing "at the end"; rest "many taps at rest" 5
leave "many taps"; forget $HEAR keys.holdTime; close_folders; shut TextEdit; comes 1 "no key is changed at the end" empty sys map; keymap

section "system: New File"
I=dev.perch.Perch.FinderSync; X="$APP/Contents/PlugIns/PerchFinder.appex"; fill; start "runs for New File" --run daylight.settings; pane Finder; turn "Add New File to Finder's menu" on
known() { pluginkit -m -i $I | grep -c '^+'; }
comes 8 "the switch makes the extension known" 1 known; puppet key cmd+w; killall Finder; sleep 4; folder "$F"; sleep 4; echo "extension: $(pgrep -x PerchFinder || echo none)"
# new_file KIND: a right click on the empty part of the window, and the kind from the menu. Finder does not list such a
# menu among its parts, so the places around the click are asked
new_file() {
  local wx wy ww wh rx ry y x n k nx ny nw; read -r wx wy ww wh <<<"$(box "$(front_of Finder)")"; rx=$((${wx:-0} + ${ww:-0} * 2 / 3)); ry=$((${wy:-0} + ${wh:-0} * 2 / 3))
  puppet rclick $rx $ry; sleep 1.5
  n=$(for y in $(seq $((ry - 330)) 11 $((ry + 420))); do [ "$y" -gt 30 ] && puppet at $((rx + 40)) "$y"; done 2>/dev/null | grep '"New File"' | head -1); [ -n "$n" ] || { echo "the menu has no New File"; shot no-new-file; puppet key esc; return 1; }
  read -r nx ny nw _ <<<"$(box "$n")"; puppet move $((nx + 30)) $((ny + 10)); sleep 1.2
  for y in 10 32 54 76 98; do for x in $((nx + nw + 40)) $((nx - 60)); do k=$(puppet at $x $((ny + y)) 2>/dev/null); case "$k" in *AXMenuItem*"\"$1\""*) puppet move $x $((ny + 10)) 6; puppet click $x $((ny + y)); return 0;; esac; done; done
  echo "the menu has no $1"; shot no-kind; puppet key esc esc; return 1
}
new_file "Text File"; comes 5 "New File makes a text file" "Untitled.txt box" has; sleep 1.2; shot new-file; puppet type "made here"; puppet key return; comes 3 "and its name waits for other words" "box made here.txt" has
new_file "Text File"; comes 5 "a second one" yes there "$F/Untitled.txt"; sleep 1; puppet key esc; new_file "Text File"; comes 5 "the next has a number" yes there "$F/Untitled 2.txt"; sleep 1; puppet key esc
chmod 555 "$F"; new_file "Text File"; told "Could not make the file" 5; shot new-file-refused; comes 0 "and nothing was made" "Untitled 2.txt Untitled.txt box made here.txt" has; chmod 755 "$F"
leave "New File"; forget finder.newFile; pluginkit -e ignore -i $I; pluginkit -r "$X"; killall Finder; sleep 2

section "system: the tools behind the icon"
# hold_awake: what keeps this Mac awake for Perch
hold_awake() { pmset -g assertions | grep -i perch | grep -oE 'PreventUserIdle(Display|System)Sleep' | sort -u | tr '\n' ' ' | sed 's/ $//'; }
icon() { puppet ax $D 4 | sed -nE 's/.*AXMenuExtra desc="Perch" \[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/p' | awk 'NR == 1 { print int($1 + $3 / 2), int($2 + $4 / 2) }'; }
PANEL='"Perch" layer 101 '; open_panel() { listed "$PANEL" && echo yes || echo no; }
menu() { puppet click $(icon); comes 2 "a click on the icon opens the panel" yes open_panel || { puppet windows Perch | head -8; return 1; }; sleep 0.8; }
tab() { local c; c=$(where "$1" --exact --role AXGroup); [ -n "$c" ] && puppet click $c; sleep 0.8; picked "$1" && pass "the panel has the tab $1" || fail "the panel has the tab $1"; }
group() { puppet find "Keyboard, " 2>/dev/null | grep -oE 'on, (open|closed)' | head -1; }
# pointer: whether it is in the middle. inspector [WORDS]: its window is there, and says that
pointer() { osascript -l JavaScript -e 'ObjC.import("AppKit"); var p = $.NSEvent.mouseLocation, s = $.NSScreen.mainScreen.frame.size; Math.abs(p.x - s.width / 2) < 3 && Math.abs(p.y - s.height / 2) < 3 ? "middle" : p.x + " " + p.y'; }
inspector() { listed '"Shortcut Inspector" layer ' && { [ $# = 0 ] || seen "$1"; } && echo yes || echo no; }
# row_of WORDS: types them into the launcher and takes the first row
row_of() { ask "$1"; puppet key return; sleep 0.4; gone || { echo "the launcher stays after $1"; tree 30; puppet key esc esc; }; }
forget panel.closedGroups; defaults write $D launcher.enabled -bool true; start "runs for the tools"; text_page; puppet key cmd+a delete cmd+s
if menu; then
  tab Tools; shot panel-tools; LACK=""; for w in "Screenshot" "Copy Text from Screen" "Pick a Color" "Scratchpad" "Clipboard History" "Perch Cleaner" "Uninstall an App" "Processes" "Tools in Settings"; do seen "$w" || LACK="$LACK, $w"; done
  [ -z "$LACK" ] && pass "the tab lists the tools" || { fail "the tab lists the tools, and not without${LACK#,}"; tree 90; }
  tab Controls; shot panel-controls; comes 1 "a group begins closed" "on, closed" group; C=$(in_sight "Keyboard, " "" 180 60 "$PANEL") && puppet click $C; comes 2 "a click opens it" "on, open" group; shot panel-group
  puppet key esc; sleep 0.8; [ "$(open_panel)" = no ] || { echo "the panel stays with Escape"; puppet click $(icon); sleep 0.8; }; comes 1 "the panel is closed" no open_panel; menu && { tab Controls; comes 1 "the group is still open" "on, open" group; tab Tools; }
  if C=$(in_sight "Pick a Color" "" 180 60 "$PANEL"); then look_for puppet click $C; comes 0 "the panel makes room for the tool" no open_panel; puppet click 700 480; comes 3 "Pick a Color from the panel copies a color" 1 white; else fail "the panel has Pick a Color"; fi
fi
comes 0 "nothing keeps the Mac awake yet" "" hold_awake
row_of "keep awake"; comes 4 "Keep Awake holds the display on" PreventUserIdleDisplaySleep hold_awake; shot keep-awake; row_of "keep awake"; comes 4 "and lets go the second time" "" hold_awake
printf before | pbcopy; row_of "pick a color"; sleep 1.2; puppet click 700 480; comes 3 "Pick a Color from the launcher copies a color" 1 white
printf 'https://example.com/a?utm_source=letter&id=7' | pbcopy; row_of "clean the copied link"; told Cleaned 2; comes 2 "the copied link has no trackers" "https://example.com/a?id=7" pbpaste
printf 'not for others' | pbcopy; row_of "clear clipboard"; told "Clipboard cleared" 2; comes 2 "the clipboard is empty" "" pbpaste
row_of scratchpad; told "The calculator is switched off" 2
puppet move 200 300; row_of "center the pointer"; comes 2 "the pointer is in the middle of the screen" middle pointer
row_of "shortcut inspector"; comes 3 "the Shortcut Inspector opens" yes inspector; puppet key cmd+c; comes 3 "it says what ⌘C does" yes inspector "Most apps: Copy"; comes 5 "and which open app has it" yes inspector "TextEdit: Copy"; shot shortcut-inspector
puppet key esc; comes 2 "Escape closes it" no inspector; leave "the tools"
# Kept awake until Perch ends, and a link that is cleaned by itself.
switch files.cleanURL; defaults write $D awake.display -bool false; start "runs with links cleaned by itself"
printf 'https://example.com/b?fbclid=x1&page=2' | pbcopy; comes 4 "a copied link loses its trackers by itself" "https://example.com/b?page=2" pbpaste
row_of "keep awake"; comes 4 "without the display, Keep Awake holds only the Mac" PreventUserIdleSystemSleep hold_awake; leave "Keep Awake was on"; comes 1 "quitting lets the Mac sleep" "" hold_awake
forget files.cleanURL awake.display launcher.enabled panel.closedGroups; shut TextEdit; close_folders; rm -rf "${P:?}"
