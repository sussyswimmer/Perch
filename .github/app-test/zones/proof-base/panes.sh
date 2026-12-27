section "a switch that waits for a permission says so"
USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
gone() { sudo sqlite3 "$SYS" "DELETE FROM access WHERE client='$D' AND service='kTCCService$1';"; }
deny() { sudo sqlite3 "$USR" "UPDATE access SET auth_value=0 WHERE client='$D' AND service='kTCCService$1' ${2:+AND indirect_object_identifier='$2'};"; }
allow() { sudo sqlite3 "$USR" "UPDATE access SET auth_value=2 WHERE client='$D' AND service='kTCCService$1' ${2:+AND indirect_object_identifier='$2'};"; }
again() { sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1; }
lines() { puppet ax $D 16 | grep -A3 '"Needs ' | grep -oE '"[^"]*"' | tr '\n' ' '; }
says() { # PANE text : the pane has a line with this text
  local l; settings "$1"; sleep 1.2; l=$(lines); case "$l" in *"$2"*) pass "$1: $l" ;; *) fail "$1 should say [$2], says [$l]" ;; esac; }
quiet() { local l; settings "$1"; sleep 1.2; l=$(lines); case "$l" in *"$2"*) fail "$1 still says [$l]" ;; *) pass "$1 says nothing of [$2], it says [$l]" ;; esac; }
quit || force
for k in windows.maximize finder.returnOpens keys.quitHold mouse.invert sound.mediaTarget launcher.enabled textGrab.key; do defaults write $D $k -bool true; done; defaults write $D sound.mediaApp music; defaults write $D notch.hiddenTabs ""
gone Accessibility; gone ScreenCapture; deny Calendar; deny AppleEvents com.apple.Music; again; open -ga Music; sleep 4; start; sleep 1; puppet windows | grep -v "^Perch\|^Dock\|^Window Server\|^Control" | head -5; puppet key esc
says Tools "Needs Accessibility"; shot pane-tools; says Finder "Needs Accessibility"; says "Mouse & Keyboard" "Needs Accessibility"; shot pane-input; says Sound "Needs Accessibility"; says Sound "Needs control of Music"; shot pane-sound
says Behavior "Needs Screen Recording"; says Clipboard "Needs Screen Recording"; shot pane-clipboard; says Panel "Needs your calendars"; shot pane-panel; says "Now Playing" "Needs control of Spotify or Music"; says Features "Needs Accessibility"; shot pane-features; quiet General "Needs "
note "the panel under the menu bar icon"; closewin; at=$(puppet windows Perch | grep "layer 25" | head -1 | sed -E "s/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \3/"); puppet click $(( ${at% *} + ${at#* } / 2 )) 12; sleep 1.2; puppet clickon Controls --role AXButton >/dev/null || puppet axpress Controls; sleep 1.2; shot panel-controls; echo "the panel says: $(puppet ax $D 16 | grep -iE "needs|accessib" | cut -c1-200 | head -4)"; puppet key esc; sleep 0.5
note "the player that is not chosen does not count"; quit || force; defaults write $D sound.mediaApp spotify; start >/dev/null; quiet Sound "Needs control of"; quit || force; defaults write $D sound.mediaApp music; start >/dev/null
note "the button"; settings Tools; sleep 1; puppet clickon "Allow Accessibility…" --role AXButton; sleep 3; puppet windows | grep -v "^Perch\|^Dock\|^Window Server\|^Control\|^Finder\|^Win" | head -5; shot allow-button; pkill -x "System Settings"; killall UserNotificationCenter universalAccessAuthWarn 2>/dev/null; sleep 1
note "the permission comes"; settings Tools; sleep 1; echo "before: $(lines)"; giveback; for i in $(seq 1 15); do sleep 1; lines | grep -q "Needs Accessibility" || break; done; lines | grep -q "Needs Accessibility" && fail "the line stays after $i s" || pass "the line goes by itself after $i s"; shot pane-tools-after; hand taps Perch | wc -l
allow Calendar; allow AppleEvents com.apple.Music; again; settings Sound; for i in $(seq 1 10); do sleep 1; lines | grep -q "control of Music" || break; done; lines | grep -q "control of Music" && fail "Sound still says it after $i s" || pass "Sound: the line goes after $i s"
note "a switch turned off takes its line along"; settings Behavior; sleep 1.2; echo "before: $(lines)"; puppet hoveron "Window previews" --exact --n 1 >/dev/null 2>&1; at=$(python3 $Z/ui.py switch "Window previews"); echo "switch at $at"; puppet click ${at% * *}; sleep 1.5; lines | grep -q "Window previews" && fail "the switch is off and the line still names it: $(lines)" || pass "the line follows the switch: [$(lines)]"; shot previews-off
pkill -x Music; quit || force; for k in windows.maximize finder.returnOpens keys.quitHold mouse.invert sound.mediaTarget launcher.enabled; do defaults write $D $k -bool false; done
