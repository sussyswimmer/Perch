section "this version ended suddenly and opened again"
setdock left false 0.5; for p in 0 1 2 3; do start >/dev/null; hid start; kill -9 "$(pid)"; sleep $p; start >/dev/null; hid "opened again after $p s"; quit || force; sleep 0.6; want "then quit" left/0/0.5; done
note "the person keeps the Dock on the right, and the second start does not hide it"
for p in 0 1 2; do setdock right false -; defaults write $D hideNativeDock -bool true; start >/dev/null; hid start; kill -9 "$(pid)"; defaults write $D hideNativeDock -bool false; sleep $p; start >/dev/null; sleep 2; want "opened after $p s with the switch off" right/0/-; quit || force; sleep 2.5; want "then quit" right/0/-; done; defaults write $D hideNativeDock -bool true
section "Restart Perch, five times"
setdock left true 0.5; tccutil reset ScreenCapture $D >/dev/null; start; hid start; closewin
( while [ ! -f /tmp/stop ]; do echo "$(st) $(puppet windows Dock | grep -c '"Dock" layer 20')"; done ) > /tmp/seen.txt & W=$!
for i in 1 2 3 4 5; do old=$(pid); pane "$PERMS"; puppet axpress "Restart Perch" --exact >/dev/null || echo "no button"; for k in $(seq 1 24); do sleep 0.25; [ -n "$(pid)" ] && [ "$(pid)" != "$old" ] && break; done; sleep 2.5; alive && [ "$(pid)" != "$old" ] && [ "$(pgrep -x Perch | wc -l)" -eq 1 ] && pass "restart $i: a new copy runs" || fail "restart $i: was $old, now $(pgrep -x Perch | tr '\n' ' ')"; done
touch /tmp/stop; wait $W 2>/dev/null; rm /tmp/stop; echo "seen (settings of the Dock, and is it on the screen): $(sort /tmp/seen.txt | uniq -c | tr '\n' ';')"; grep -vq "^right/1/1000 0$" /tmp/seen.txt && fail "the system Dock showed during a restart" || pass "the system Dock never showed"
quit; sleep 0.6; want "quit after five restarts" left/1/0.5; kept
section "the shortcut of the system Dock"
start >/dev/null; sleep 1; puppet key cmd+opt+d; sleep 0.8; echo "after ⌥⌘D: $(st)"; quit; sleep 0.8; want "quit within 2 s of ⌥⌘D" left/1/0.5
setdock left true 0.5; start >/dev/null; sleep 1; puppet key cmd+opt+d; sleep 0.8; echo "after ⌥⌘D: $(st)"; sleep 26; hid "26 s later it is hidden again"; quit; sleep 0.8; want "quit after that" left/1/0.5
section "the switches in Settings"
setdock left true 0.5; start >/dev/null; pane "$GENERAL"; sleep 0.4; puppet hoveron "Hide the system Dock" --exact >/dev/null; at=$(python3 $Z/ui.py switch "Hide the system Dock" | cut -d' ' -f1,2); echo "switch at $at"; for i in 1 2 3 4 5 6 7 8 9; do puppet click $at; sleep 0.12; done; sleep 4; settle left/1/0.5; hs() { defaults read $D hideNativeDock 2>/dev/null || echo 1; }; match() { if [ "$(hs)" = 0 ]; then want "$1, hiding is off" left/1/0.5; else hid "$1, hiding is on"; fi; }; match "after nine quick clicks"; puppet click $at; sleep 3; match "one more click"; [ "$(hs)" = 1 ] || { puppet click $at; sleep 3; match "and one more"; }; shot switches
flip "Use Perch as the dock"; sleep 2; want "Perch's dock off" left/1/0.5; flip "Use Perch as the dock"; sleep 2; hid "Perch's dock on"; quit; sleep 0.8; want "quit" left/1/0.5; kept
