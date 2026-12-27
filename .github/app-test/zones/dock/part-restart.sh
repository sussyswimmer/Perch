section "Restart Perch, the button beside a missing permission"
setdock left true 0.5; tccutil reset ScreenCapture $D; start; closewin; pane "$PERMS"; shot permissions
old=$(pid); puppet axpress "Restart Perch" --exact || puppet clickon "Restart Perch"; for i in 1 2 3 4 5 6 7 8; do echo "  $i: $(st) perch $(pid) ticket $(cat "$SUP/dock-restore" 2>/dev/null | wc -l)"; sleep 1; done
[ -n "$(pid)" ] && [ "$(pid)" != "$old" ] && pass "a new copy runs" || fail "no new copy: was $old, is $(pid)"; hid "after Restart Perch"
pane "$PERMS"; puppet axpress "Restart Perch" --exact; sleep 2.5; pane "$PERMS"; puppet axpress "Restart Perch" --exact; sleep 5; hid "two in a row"; alive && pass "runs" || fail "gone"; kept; quit; want "quit after Restart Perch" left/1/0.5
section "Restart Perch while the new copy cannot come up"
start; pane "$PERMS"; mv /Applications/Perch.app /Applications/P2.app; puppet axpress "Restart Perch" --exact; sleep 8; alive || echo "Perch is gone"; echo "system Dock: $(st)"; kept; sysdock; mv /Applications/P2.app /Applications/Perch.app; start; quit; want "after the next start and quit" left/1/0.5
