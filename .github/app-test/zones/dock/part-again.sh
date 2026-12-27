section "again, each from a clean start"
clean() { quit >/dev/null 2>&1; for k in saved foreign autohide delay orientation; do defaults delete $D nativeDock.$k 2>/dev/null; done; rm -f "$SUP/dock-restore"; }
for own in "right - -" "right true 0.2" "bottom false 0" "- true -"; do clean; setdock $own; O=$(st); start; hid "own $own"; quit; want "quit, own $own" "$O"; clean; setdock $own; start; force; sleep 5; want "kill -9, own $own" "$O"; done
note "changed by hand after a kill, in System Settings' own keys"; clean; setdock left true 0.5; start; force; sleep 5; echo "after the kill $(st)"; setdock bottom false -; echo "the person's $(st)"; start; quit; want "quit" bottom/0/-
section "the folder cannot be written, the file is a link"
clean; setdock - - -; put mine; chmod 555 "$SUP"; start; pane "$SPACES"; puppet axpress "New" --exact; sleep 1; echo "shown: $(puppet find "Space " --role AXStaticText | head -2 | cut -c1-80)"; shot readonly; puppet windows Perch; quit; lay; chmod 755 "$SUP"
put mine; rm -rf ~/synced; mkdir -p ~/synced; mv "$F" ~/synced/layout.json; ln -s ~/synced/layout.json "$F"; ls -l "$F"; start; lay; pane "$SPACES"; puppet axpress "New" --exact; sleep 1; ls -l "$F" ~/synced; quit; rm -f "$F"
section "Restart Perch on a busy Mac"
put mine; clean; setdock left true 0.5; tccutil reset ScreenCapture $D >/dev/null; start; closewin
one() { pane "$PERMS"; local old; old=$(pid); puppet axpress "Restart Perch" --exact >/dev/null; "$@"; sleep 7; if [ -n "$(pid)" ] && [ "$(pid)" != "$old" ]; then echo "  new copy, Dock $(st)"; else echo "  NO PERCH (was $old, is $(pid)), Dock $(st)"; fail "restart left no Perch"; start; fi; }
for i in 1 2 3; do one true; done
note "with every core busy"; L=""; for i in $(seq 1 24); do yes > /dev/null & L="$L $!"; done; sleep 2; for i in 1 2 3 4 5; do one true; done; kill $L; sleep 1
note "the old copy held for a second while it quits"; stall() { local p; p=$(pid); [ -n "$p" ] && kill -STOP $p; sleep 1.2; [ -n "$p" ] && kill -CONT $p; }; for i in 1 2 3; do one stall; done; kept; quit; echo "Dock after the last quit $(st)"
