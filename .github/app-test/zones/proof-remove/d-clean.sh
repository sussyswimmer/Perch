# Cleanup: the cache of an app that is opened while the question stands.
section "D1 a cache whose app is opened meanwhile"
mkapp "$HOME/Applications/ProbeOpen.app" com.probe.open; mkapp "$HOME/Applications/ProbeBehind.app" com.probe.behind 1.0 "<key>LSUIElement</key><true/>"; mkapp "$HOME/Applications/ProbeShut.app" com.probe.shut
for n in open behind shut; do blob "$C/com.probe.$n/c.bin" 5000000; done
restart; cleaner; only; tap 'AXButton desc="Scan"' 1 1; waitfor 'AXButton desc="Review"' 300; tap 'AXButton desc="Review"' 1 1.5; shot clean-list
B=$(sums "$C/com.probe.open" "$C/com.probe.behind"); try "two apps are opened during the question"; ask "Move to Trash" clean; had "the question" asks clean; for n in open behind shut; do had "the cache of $n is in it" grep -q "com.probe.$n" "$OUT/clean-sheet.txt"; done
had "none of them runs" not pgrep -f 'Probe(Open|Behind|Shut).app'; opened "$HOME/Applications/ProbeOpen.app"; opened "$HOME/Applications/ProbeBehind.app"; had "one with a window runs" runs "$HOME/Applications/ProbeOpen.app"; had "one without a window runs" runs "$HOME/Applications/ProbeBehind.app"
go clean; for i in 1 2 3; do [ -n "$NOTE" ] && break; sleep 2; page; NOTE=$(python3 $ZD/ui.py note "$SAID" < "$T/page.txt"); done; echo "    says: $NOTE"
did "the cache of the closed app went" gone "$C/com.probe.shut/c.bin"; saw "both others are as they were" intact "$B" "$(sums "$C/com.probe.open" "$C/com.probe.behind")"; saw "Perch says that two stayed" says '2 items were in use and stayed'
pkill -f ProbeOpen.app; pkill -f ProbeBehind.app; quit
