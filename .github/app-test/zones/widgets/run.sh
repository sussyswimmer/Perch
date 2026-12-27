# app: 0.19.0
# os: macos-26
# minutes: 15
. .github/app-test/zones/widgets/common.sh
sw_vers | tr '\n' ' '; echo
swiftc -O $Z/cardprobe.swift -o /tmp/cardprobe 2>&1 | grep error:
low() { shot "$1" 0 $((H-460)) $W 460; }
month() { puppet ax $D 14 2>/dev/null | grep -oE 'AXStaticText value="(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)"' | grep -oE '[A-Z]{3}"'; }
hint() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText' | grep -E ',(9[56][0-9]) 228x' | grep -oE 'value="[^"]*"'; }
nosettings() { osascript -e 'tell application "System Events" to tell process "Perch" to click (first button of window "Perch Settings" whose subrole is "AXCloseButton")' 2>&1 | head -1; sleep 0.6; }
defaults write $D weatherCity -string "Zürich"
T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
section "a small panel built the same way"
for v in app fillhit nomask noblur; do echo "- $v"; /tmp/cardprobe behind > /tmp/b.txt & B=$!; sleep 1.5; /tmp/cardprobe card $v > /tmp/c.txt & C=$!; sleep 1.5
  puppet move 500 700 5; sleep 0.4; puppet move 735 325 8; sleep 0.4; puppet click 735 325; sleep 0.4; puppet move 750 420 10; sleep 0.5; puppet move 760 430 10; sleep 0.4; puppet scroll 760 430 40; sleep 0.3; puppet click 760 430; sleep 0.4; [ $v = app ] && shot probe 300 200 1100 700
  sed 's/^/   /' /tmp/c.txt; sort /tmp/b.txt | uniq -c | sed 's/^/   /'; kill $C $B; wait $C $B 2>/dev/null; done
section "arrows"
lay "$T"; nosettings
section "with a window of another program behind"
/tmp/cardprobe behind > /tmp/b.txt & B=$!; sleep 2; hover date:m b0; puppet front; month; read X Y < <(puppet center "The month after"); puppet click $X $Y; sleep 0.6; month; puppet click $((X-60)) $((Y+60)); sleep 0.5; low b1; cat /tmp/b.txt
: > /tmp/b.txt; hover dotClock:m b2; puppet click 600 974; sleep 0.6; puppet type "oslo"; sleep 0.6; low b3; echo "typed after a click beside the words:"; cat /tmp/b.txt; puppet key return; sleep 0.6; defaults read $D world.cities 2>&1 | tail -1
: > /tmp/b.txt; hover dotClock:m b4; puppet click 384 975; sleep 0.6; puppet type "oslo"; sleep 0.6; low b5; echo "typed after a click on the words:"; cat /tmp/b.txt; puppet key return; sleep 0.8; defaults read $D world.cities 2>&1 | tail -1
: > /tmp/b.txt; hover dotClock:m b6; for p in "798 843 25" "830 790 25" "760 880 25"; do puppet move $p; sleep 0.8; hint; done; puppet scroll 798 843 200; sleep 0.7; low b7; sort /tmp/b.txt | uniq -c; kill $B; wait $B 2>/dev/null
section end
alive; crashes
