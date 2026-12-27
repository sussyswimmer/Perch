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
for m in plain rich resized resized-rich; do echo "- $m"; /tmp/gprobe $m > /tmp/g.txt & G=$!; sleep 2; puppet move 362 1050 5; sleep 0.3; puppet move 420 890 15; sleep 0.5; echo "   on a lower box:"; tr '\n' ';' < /tmp/g.txt; echo; : > /tmp/g.txt; puppet move 420 830 10; sleep 0.5; echo "   on an upper box:"; tr -d '\0' < /tmp/g.txt | tr '\n' ';'; echo; : > /tmp/g.txt; puppet move 798 843 20; sleep 0.5; puppet move 804 849 6; puppet scroll 804 849 40; sleep 0.4; echo "   on the globe:"; tr -d '\0' < /tmp/g.txt | sort | uniq -c; shot "window-$m" 0 $((H-460)) $W 460; kill $G; wait $G 2>/dev/null; done
section "the app on a small display, and with the clock at the right end"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
dump() { puppet ax $D 14 2>/dev/null | grep -E 'Remove (O|L|N|T)|AXStaticText' | grep -E 'Remove|,(9[0-9][0-9]|6[0-9][0-9]) ' | grep -v 'GB\|Week\|Day ' | tail -4 | cut -c1-130; }
lay "cpu:m,ram:c,network:c,disk:c,events:m,date:m,weather:m,monthGrid:c,daysLeft:c,digitalClock:c,topCPU:m,dotClock:m"; nosettings; hover dotClock:m r0; G=$(puppet center Globe); echo "globe at $G"; O=$(puppet center "Oslo"); echo "Oslo at $O"; puppet move $O 20; sleep 0.8; dump; shot right-cell 0 $((H-460)) $W 460; puppet move $G 20; sleep 0.8; dump; puppet scroll $G 120; sleep 0.6; shot right-globe 0 $((H-460)) $W 460
puppet mode 1024 768; sleep 4; lay "dotClock:m,date:m,weather:m,cpu:m,ram:c,disk:c,events:m"; nosettings; puppet windows Perch | grep 'layer 20'; X=$(puppet ax $D 14 | grep -m1 -oE 'AXUnknown desc="[0-9]+:[0-9]+[^"]*" help="Open Calendar" \[[0-9]+,[0-9]+' | grep -oE '[0-9]+,[0-9]+$'); echo "clock at $X"; puppet move 512 300 5; puppet move $((${X%,*}+60)) $((${X#*,}+26)) 8; sleep 1.5; G=$(puppet center Globe); echo "globe at $G"; shot small0; puppet move $G 20; sleep 0.8; dump; puppet scroll $G 120; sleep 0.6; shot small-globe; puppet mode 1920 1080
section end
crashes
