# app: 0.19.0
# os: macos-26 macos-15
# minutes: 20
. .github/app-test/zones/widgets/common.sh
export TERM=xterm
sw_vers | tr '\n' ' '; echo
hint() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText' | grep -E ',(9[56][0-9]) 228x' | grep -oE 'value="[^"]*"'; }
tree() { printf '%s\n' "expr -l objc -O -- (NSString *)[[(NSWindow *)[(NSApplication *)[NSApplication sharedApplication] windowWithWindowNumber:$2] contentView] _subtreeDescription]" detach quit > $OUT/ask.txt; guard 90 sudo lldb -p $1 --batch -s $OUT/ask.txt > $3 2>&1; }
# ask FILE : runs the commands of FILE in the app and goes away again
ask() { printf '%s\n' detach quit >> $1; guard 60 sudo lldb -p $(pid) --batch -s $1 2>&1; }
# first ADDRESS NAME X Y : does the app come to ADDRESS when the pointer goes to X Y
first() { rm -f /tmp/f; mkfifo /tmp/f; sudo lldb -p $(pid) < /tmp/f > $OUT/first-$2.txt 2>&1 & exec 7> /tmp/f; echo "script lldb.debugger.SetAsync(True)" >&7; echo "breakpoint set -a $1 -o true" >&7; echo continue >&7; sleep 6
  puppet move $3 $4 25; sleep 1; puppet move $(($3+6)) $(($4+6)) 6; sleep 1.5
  if grep -q 'stop reason = \(one-shot \)\{0,1\}breakpoint' $OUT/first-$2.txt; then echo "$2: CALLED"; else echo "$2: not called, app answers: $(guard 5 puppet ax $D 14 2>/dev/null | grep -c AXStaticText) texts"; fi
  echo "breakpoint delete -f" >&7; echo "process interrupt" >&7; sleep 1; echo detach >&7; echo quit >&7; exec 7>&-; sleep 2; }
section "does the first pointer call arrive"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
lay "dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"; hover dotClock:m a0; N=$(puppet windows Perch | grep 'layer 21' | grep -oE '#[0-9]+' | tr -d '#'); tree $(pid) $N $OUT/views.txt
G=$(grep -oE 'Tracker7Tracker 0x[0-9a-f]+' $OUT/views.txt | head -1 | awk '{print $2}'); C=$(grep -oE '12TrackingView 0x[0-9a-f]+' $OUT/views.txt | sed -n 2p | awk '{print $2}'); echo "globe $G cell $C"
{ for q in "$G mouseEntered:" "$G mouseMoved:" "$C mouseEntered:"; do set -- $q; echo "expr -l objc -- (void *)class_getMethodImplementation((Class)object_getClass((id)$1), (SEL)sel_registerName(\"$2\"))"; done; for v in $G $C; do echo "expr -l objc -O -- (id)[(id)[(id)[(id)$v valueForKey:@\"trackingAreas\"] firstObject] _ivarDescription]"; done; } > $OUT/ask1.txt; ask $OUT/ask1.txt > $OUT/imps.txt
set -- $(grep -oE '= 0x[0-9a-f]{12,}' $OUT/imps.txt | head -3 | awk '{print $2}'); echo "addresses $*"; grep -A40 'ivarDescription\]' $OUT/imps.txt | cut -c1-150
hover dotClock:m a1 > /dev/null; first $3 "cell-entered" 420 830
hover dotClock:m a2 > /dev/null; first $1 "globe-entered" 798 843
hover dotClock:m a3 > /dev/null; first $2 "globe-moved" 798 843
section "after the tracking areas are made again"
hover dotClock:m b0 > /dev/null; puppet move 798 843 20; sleep 0.8; echo "before: $(hint)"; tree $(pid) $N $OUT/views2.txt; for v in $(grep -oE '(Tracker7Tracker|12TrackingView) 0x[0-9a-f]+' $OUT/views2.txt | awk '{print $2}' | tail -2); do echo "expr -l objc -- (void)[(id)$v updateTrackingAreas]"; done > $OUT/ask2.txt; ask $OUT/ask2.txt | grep error; for p in "790 830" "812 850" "830 800"; do puppet move $p 10; sleep 0.6; echo "after: $(hint)"; done; puppet scroll 798 843 120; sleep 0.8; shot b1 0 $((H-460)) $W 460
section "the app's globe in the copy of the card"
quit || force
mkdir -p /tmp/cc; cp $Z/cardcopy.swift src/Sources/Perch/Globe.swift src/Sources/Perch/GlobeData.swift src/Sources/Perch/GlobeView.swift /tmp/cc/
python3 - <<'Q'
s='src/Sources/Perch/'; t=open(s+'Support.swift').read(); h=open(s+'HoverCards.swift').read(); g=open('.github/app-test/zones/widgets/globeprobe.swift').read()
cut=lambda x,a,b: x[x.index(a):x.index(b)]
open('/tmp/cc/Pieces.swift','w').write('import AppKit\nimport SwiftUI\nfinal class DockPanel: NSPanel { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { false } }\n'+cut(t,'struct HoverTracker','final class ActionItem')+cut(h,'struct CardPlace: Equatable','/// The dock a hovered tile is in')+cut(h,'struct CardShape: Shape','/// The card in its window')+cut(g,'struct TileStyle','final class Panel'))
Q
swiftc -O -parse-as-library /tmp/cc/*.swift -o /tmp/cardcopy 2>&1 | grep error:
for v in globe globe-nomask globe-noblur globe-nostroke globe-fillhit; do echo "- $v"; puppet move 960 400 4; /tmp/cardcopy $v > /tmp/c.txt & C=$!; sleep 2.5; puppet move 362 1050 5; sleep 0.4; puppet move 420 840 15; sleep 0.6; echo CELL >> /tmp/c.txt; puppet move 798 843 20; sleep 0.5; puppet move 806 849 6; puppet scroll 806 849 40; sleep 0.6; grep -v WINDOW /tmp/c.txt | tr -d '\0' | tr '\n' ';' | cut -c1-400; echo; shot copy-$v 0 $((H-460)) $W 460; kill $C; wait $C 2>/dev/null; done
section end
crashes
