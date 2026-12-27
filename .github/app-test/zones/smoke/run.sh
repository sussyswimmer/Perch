# app: 0.19.0
# os: macos-26
section "first launch"
puppet windows | head -40
start --fresh
for i in 1 2 3; do sleep 3; shot fresh-$i; done
puppet windows Perch; puppet front
section "everyday launch"
restart
sleep 2; shot launched
puppet windows Perch
puppet ax $D 6 | head -150
section "the pointer and the keys arrive"
closewin; shot closed
puppet screens; puppet move 960 4; sleep 1; shot notch-open; puppet windows Perch
puppet move 300 500; sleep 1
settings Behavior; shot settings-behavior
puppet find "Magnif" || true
section "end"
cpu; quit && pass "quits" || fail "quits"
defaults read com.apple.dock autohide-delay; defaults read com.apple.dock autohide
crashes; head -40 "$OUT/perch-err.log"
bin/vdisplay 1440 900 & V=$!; sleep 3; puppet screens; kill $V
# run 1798353797
