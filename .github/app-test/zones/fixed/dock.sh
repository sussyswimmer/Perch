# The system Dock comes back, whatever ends Perch.
. .github/app-test/zones/dock/d.sh
unset AXAPP; giveback
section "ten quits, each after the two second look has run a while"
setdock left true 0.5
for i in $(seq 1 10); do start >/dev/null; sleep $((i % 3 * 2 + 4)).$i; quit; sleep 1; want "quit $i" left/1/0.5; done; kept; sleep 6; want "and stays" left/1/0.5
. $Z/part-life.sh
sed '/^section "Restart Perch while the new copy cannot come up"/,$d' $Z/part-restart.sh > /tmp/restart.sh; . /tmp/restart.sh
section "Restart Perch while the new copy cannot come up"
start; pane "$PERMS"; mv /Applications/Perch.app /Applications/P2.app; puppet axpress "Restart Perch" --exact; for i in 1 2 3 4 5 6 7; do sleep 5; echo "  $((i*5)) s: $(st) perch $(pid)"; [ "$(st)" = left/1/0.5 ] && break; done; want "the Dock comes back by itself" left/1/0.5; sysdock; mv /Applications/P2.app /Applications/Perch.app; start; quit; want "after the next start and quit" left/1/0.5
