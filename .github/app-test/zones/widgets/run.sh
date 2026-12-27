# app: 0.19.0
# os: macos-15
# minutes: 20
. .github/app-test/zones/widgets/common.sh
export TERM=xterm
hint() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText' | grep -E ',(9[56][0-9]) 228x' | grep -oE 'value="[^"]*"'; }
# tree PID WINDOW FILE
tree() { printf '%s\n' "expr -l objc -O -- (NSString *)[[(NSWindow *)[(NSApplication *)[NSApplication sharedApplication] windowWithWindowNumber:$2] contentView] _subtreeDescription]" detach quit > $OUT/ask.txt; guard 90 sudo lldb -p $1 --batch -s $OUT/ask.txt > $3 2>&1; }
section "which pointer calls reach the views of the card"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
lay "dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"; hover dotClock:m a0
N=$(puppet windows Perch | grep 'layer 21' | grep -oE '#[0-9]+' | tr -d '#'); tree $(pid) $N $OUT/views.txt
grep -oE '(Tracker7Tracker|12TrackingView) 0x[0-9a-f]+ f=\([0-9,-]+\)' $OUT/views.txt
G=$(grep -oE 'Tracker7Tracker 0x[0-9a-f]+' $OUT/views.txt | head -1 | awk '{print $2}'); C=$(grep -oE '12TrackingView 0x[0-9a-f]+' $OUT/views.txt | head -1 | awk '{print $2}')
{ echo "script lldb.debugger.SetAsync(False)"
for v in $G $C; do for m in mouseEntered: mouseMoved: mouseExited:; do echo "expr -l objc -- (void *)class_getMethodImplementation((Class)object_getClass((id)$v), (SEL)sel_registerName(\"$m\"))"; done; done; echo detach; echo quit; } > $OUT/imp.txt
guard 90 sudo lldb -p $(pid) --batch -s $OUT/imp.txt > $OUT/imps.txt 2>&1; grep -oE '= 0x[0-9a-f]+.*' $OUT/imps.txt
set -- $(grep -oE '= 0x[0-9a-f]+' $OUT/imps.txt | awk '{print $2}'); echo "found $# addresses"
rm -f /tmp/f; mkfifo /tmp/f; sudo lldb -p $(pid) < /tmp/f > $OUT/calls.txt 2>&1 & L=$!; exec 7> /tmp/f
echo "script lldb.debugger.SetAsync(True)" >&7
for w in "$1 globe-entered" "$2 globe-moved" "$3 globe-left" "$4 hover-entered" "$6 hover-left"; do echo "breakpoint set -a ${w% *} -G true -C 'script print(\"CALL ${w#* }\")' -C 'register read x0'" >&7; done
echo "breakpoint list" >&7; echo continue >&7; sleep 6
step() { echo "script print('STEP $1')" >&7; sleep 0.5; }
step "on the cell of Oslo"; puppet move 420 830 20; sleep 1.5
step "on the globe"; puppet move 798 843 25; sleep 1; for p in "790 830" "810 850" "830 800" "760 880"; do puppet move $p 8; sleep 0.5; done; hint
step "wheel"; puppet scroll 798 843 120; sleep 1
step "back to the cell of Oslo"; puppet move 420 830 25; sleep 1.5
echo "process interrupt" >&7; sleep 1; echo "breakpoint list" >&7; echo detach >&7; echo quit >&7; sleep 3; exec 7>&-; kill $L 2>/dev/null
grep -E 'STEP|CALL|x0 = |hit count|error' $OUT/calls.txt | grep -v 'script print\|breakpoint set' | uniq -c | cut -c1-200 | head -120; alive; shot a1 0 $((H-460)) $W 460
section "the same globe alone, its views"
quit || force
S=src/Sources/Perch; mkdir -p /tmp/gp; cp $S/Globe.swift $S/GlobeData.swift $S/GlobeView.swift $Z/globeprobe.swift /tmp/gp/
python3 - <<'Q'
t=open('src/Sources/Perch/Support.swift').read(); i=t.index('struct HoverTracker'); j=t.index('/// Hosting view for a panel of a fixed size'); open('/tmp/gp/Hover.swift','w').write('import AppKit\nimport SwiftUI\n'+t[i:j])
Q
swiftc -O -parse-as-library /tmp/gp/*.swift -o /tmp/gprobe 2>&1 | grep error:
/tmp/gprobe resized-rich > /tmp/g.txt & G=$!; sleep 2.5; puppet move 798 843 20; sleep 0.6; N=$(puppet windows gprobe | grep -oE '#[0-9]+' | head -1 | tr -d '#'); echo "window $N"; tree $G $N $OUT/views-alone.txt; grep -B2 -E 'TrackingView|Tracker7Tracker' $OUT/views-alone.txt | grep -oE '(_NSInheritedView|HoverTracker__|PointerTracker__|Tracker7Tracker|12TrackingView) 0x[0-9a-f]+ f=\([0-9,-]+\)'; sort /tmp/g.txt | uniq -c; kill $G; wait $G 2>/dev/null
section end
crashes
