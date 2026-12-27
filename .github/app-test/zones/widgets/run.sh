# app: 0.19.0
# os: macos-26 macos-15
# minutes: 25
. .github/app-test/zones/widgets/common.sh
export TERM=xterm
sw_vers | tr '\n' ' '; echo
hint() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText' | grep -E ',(9[56][0-9]) 228x' | grep -oE 'value="[^"]*"'; }
tree() { printf '%s\n' "expr -l objc -O -- (NSString *)[[(NSWindow *)[(NSApplication *)[NSApplication sharedApplication] windowWithWindowNumber:$2] contentView] _subtreeDescription]" detach quit > $OUT/ask.txt; guard 90 sudo lldb -p $1 --batch -s $OUT/ask.txt > $3 2>&1; }
swiftc -O $Z/cardprobe.swift -o /tmp/cardprobe 2>&1 | grep error:; swiftc -O $Z/hitmap.swift -o /tmp/hitmap 2>&1 | grep error:
mkdir -p /tmp/cc; cp $Z/cardcopy.swift /tmp/cc/
python3 - <<'Q'
s='src/Sources/Perch/'; t=open(s+'Support.swift').read(); h=open(s+'HoverCards.swift').read()
cut=lambda x,a,b: x[x.index(a):x.index(b)]
open('/tmp/cc/Pieces.swift','w').write('import AppKit\nimport SwiftUI\nfinal class DockPanel: NSPanel { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { false } }\n'+cut(t,'struct HoverTracker','final class ActionItem')+cut(h,'struct CardPlace: Equatable','/// The dock a hovered tile is in')+cut(h,'struct CardShape: Shape','/// The card in its window'))
Q
swiftc -O -parse-as-library /tmp/cc/*.swift -o /tmp/cardcopy 2>&1 | grep error:
map() { /tmp/hitmap 318 701 942 1009 ${2:-12} $1; }
/tmp/cardprobe behind 1040 > /tmp/b.txt & BACK=$!; sleep 2
section "which window takes a click, over the app's cards"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
lay "dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"; hover dotClock:m a0; N=$(puppet windows Perch | grep 'layer 21' | grep -oE '#[0-9]+' | tr -d '#'); echo "clock card, window $N"; map $N 8
hover date:m a1; echo "date card"; map $N; away
section "which pointer calls reach the views of the card"
hover dotClock:m b0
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
section "the map after a nudge"
hover dotClock:m n0
for k in display invalidateShadow orderFrontRegardless; do printf '%s\n' "expr -l objc -- (void)[(NSWindow *)[(NSApplication *)[NSApplication sharedApplication] windowWithWindowNumber:$N] $k]" detach quit > $OUT/ask.txt; guard 60 sudo lldb -p $(pid) --batch -s $OUT/ask.txt > $OUT/nudge.txt 2>&1; grep error $OUT/nudge.txt | head -2; sleep 0.7; echo "- after $k"; map $N | grep ' = '; done
section "the same map over copies of the card"
quit || force
for v in exact fillhit plainfill tapfill nomask noblur nostroke strokehit fullsize exact; do echo "- $v"; /tmp/cardcopy $v > /tmp/c.txt & C=$!; sleep 2.2; map $(grep -m1 -oE '[0-9]+' /tmp/c.txt) | if [ $v = exact ]; then cat; else grep ' = '; fi; shot copy-$v 0 $((H-460)) $W 460; kill $C; wait $C 2>/dev/null; done
kill $BACK; wait $BACK 2>/dev/null
section end
crashes
