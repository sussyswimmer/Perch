section "the system Dock: own values left, auto-hide after half a second"
settle() { local i; for i in $(seq 1 12); do [ "$(st)" = "$1" ] && return; sleep 0.5; done; }
setdock left true 0.5; echo "before: $(st) tilesize $(defaults read com.apple.dock tilesize 2>&1 | tail -1)"; sysdock
start; hid "start"; kept; sysdock; pgrep -fl perch-watchdog | cut -c1-60
quit; want "quit" left/1/0.5; kept; pgrep -fl perch-watchdog | wc -l
start; force; for i in 1 2 3 4 5 6; do echo "  $i s after kill -9: $(st)"; [ "$(st)" = left/1/0.5 ] && break; sleep 1; done; want "kill -9" left/1/0.5; kept
start; hid "start after kill -9"; kill -TERM "$(pid)"; sleep 3; want "SIGTERM" left/1/0.5
start; closewin; pane "$GENERAL"; flip "Use Perch as the dock"; sleep 2; want "Perch's dock off" left/1/0.5; puppet windows Perch; shot dock-off; quit; want "quit with the dock off" left/1/0.5
start; want "start with the dock off" left/1/0.5; pane "$GENERAL"; flip "Use Perch as the dock"; sleep 2; hid "dock on again"
flip "Hide the system Dock"; sleep 2; want "hide switched off" left/1/0.5; sysdock; shot both-docks; quit; want "quit with hide off" left/1/0.5
start; want "start with hide off" left/1/0.5; pane "$GENERAL"; flip "Hide the system Dock"; sleep 2; hid "hide on again"; quit; want "quit after that" left/1/0.5
section "own values: none"
setdock - - -; start; hid "start"; quit; want "quit" -/-/-; start; force; settle -/-/-; want "kill -9" -/-/-
section "own values: right edge"
setdock right - -; start; hid "start"; quit; want "quit" right/-/-; start; force; settle right/-/-; want "kill -9" right/-/-
section "own values: bottom, auto-hide off by hand"
setdock bottom false 0; start; hid "start"; quit; want "quit" bottom/0/0
section "changed by hand while Perch is closed after a kill"
for n in 1 2; do
  setdock left true 0.5; start; force; settle left/1/0.5; echo "after kill: $(st)"; kept
  setdock bottom false -; echo "the person's new values: $(st)"; start; hid "start"; kept; quit; want "quit gives the new values ($n)" bottom/0/-
done
section "changed by hand while Perch runs"
setdock left true 0.5; start; defaults write com.apple.dock orientation -string bottom; defaults write com.apple.dock autohide -bool false; killall Dock; sleep 1; quit; echo "after quit: $(st)"
section "quick restarts"
setdock left true 0.5
start; force; open -a /Applications/Perch.app; for i in $(seq 1 14); do echo "  $((i*2)) s: $(st) perch $(pid)"; sleep 2; [ $i -gt 6 ] && [ "$(st)" = right/1/1000 ] && break; done; hid "kill -9 and open at once"; quit; want "quit" left/1/0.5
start; quit; open -a /Applications/Perch.app; sleep 1; quit; open -a /Applications/Perch.app; sleep 4; hid "two quick restarts"; alive && pass "runs" || fail "does not run"; quit; want "quit" left/1/0.5
start; kill -9 "$(pid)"; open -a /Applications/Perch.app; sleep 1; kill -9 "$(pid)"; sleep 5; want "two kills in a row" left/1/0.5; kept
section "the folder cannot be written"
start; quit; chmod 555 "$SUP"; ls -ld "$SUP"; start; hid "start"; kept; force; sleep 5; want "kill -9 with a read-only folder" left/1/0.5; start; quit; want "quit with a read-only folder" left/1/0.5; chmod 755 "$SUP"
section "the disk helper is gone"
start; pkill -f perch-watchdog; sleep 1; pgrep -fl perch-watchdog | wc -l; force; sleep 5; echo "kill -9 without the helper: $(st)"; start; quit; want "the next start and quit put it back" left/1/0.5
