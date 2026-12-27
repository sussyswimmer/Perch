# app: 0.19.0
# os: macos-15
# minutes: 25
. .github/app-test/zones/widgets/common.sh
nosettings() { osascript -e 'tell application "System Events" to tell process "Perch" to click (first button of window "Perch Settings" whose subrole is "AXCloseButton")' 2>&1 | head -1; sleep 0.6; }
section "the app's globe in a window like the card's"
S=src/Sources/Perch; mkdir -p /tmp/gp; cp $S/Globe.swift $S/GlobeData.swift $S/GlobeView.swift $Z/globeprobe.swift /tmp/gp/
python3 - <<'P'
t=open('src/Sources/Perch/Support.swift').read(); i=t.index('struct HoverTracker'); j=t.index('/// Hosting view for a panel of a fixed size'); open('/tmp/gp/Hover.swift','w').write('import AppKit\nimport SwiftUI\n'+t[i:j])
P
swiftc -O -parse-as-library /tmp/gp/*.swift -o /tmp/gprobe 2>&1 | grep error:
for m in all no-mask no-blur no-offset none; do echo "- $m"; /tmp/gprobe $m > /tmp/g.txt & G=$!; sleep 1.5; puppet move 362 1050 5; sleep 0.3; puppet move 420 890 15; sleep 0.5; echo "   on box two:"; cat /tmp/g.txt; : > /tmp/g.txt; puppet move 420 830 10; sleep 0.5; echo "   on box one:"; cat /tmp/g.txt; : > /tmp/g.txt; puppet move 798 843 20; sleep 0.5; puppet move 804 849 6; puppet scroll 804 849 40; sleep 0.4; echo "   on the globe:"; sort /tmp/g.txt | uniq -c; [ $m = all ] && shot window-all 0 $((H-460)) $W 460; kill $G; wait $G 2>/dev/null; done
section "where the app's card notices the pointer"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
lay "$T"; nosettings; hover dotClock:m a0; puppet ax $D 14 | grep -E 'Oslo|London|New York|Tokyo|Globe' | cut -c1-110
seen() { puppet ax $D 14 2>/dev/null | grep -oE 'Remove [A-Za-z ]*|AXStaticText value="[^"]*[0-9]:[0-9][0-9]( [AP]M)?" \[[6-9][0-9][0-9],9[5-8][0-9]' | grep -v 'Remove Dot' | sort -u | tr '\n' ';'; }
echo "down the cells at x 420"; for y in 985 960 940 920 900 885 870 860 850 830 815 805 790 770 750 730 710; do puppet move 420 $y 6; sleep 0.45; echo "y $y: $(seen)"; done
echo "over the globe"; for y in 960 930 900 870 840 810 780 750 720 700; do for x in 640 700 760 820 880 910; do puppet move $x $y 4; sleep 0.3; R=$(seen); [ -n "$R" ] && echo "$x,$y: $R"; done; done; echo "scan done"
puppet move 798 843 10; sleep 0.5; shot scan-end 0 $((H-460)) $W 460
section end
crashes
