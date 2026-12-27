# app: 0.19.0
# os: macos-26 macos-15
# minutes: 20
. .github/app-test/zones/widgets/common.sh
export TERM=xterm
sw_vers | tr '\n' ' '; echo
swiftc -O $Z/cardprobe.swift -o /tmp/cardprobe 2>&1 | grep error:; swiftc -O $Z/hitmap.swift -o /tmp/hitmap 2>&1 | grep error:
section "the app's globe in the copy of the card"
quit || force
mkdir -p /tmp/cc; cp $Z/cardcopy.swift src/Sources/Perch/Globe.swift src/Sources/Perch/GlobeData.swift src/Sources/Perch/GlobeView.swift /tmp/cc/
python3 - <<'Q'
s='src/Sources/Perch/'; t=open(s+'Support.swift').read(); h=open(s+'HoverCards.swift').read(); g=open('.github/app-test/zones/widgets/globeprobe.swift').read()
cut=lambda x,a,b: x[x.index(a):x.index(b)]
open('/tmp/cc/Pieces.swift','w').write('import AppKit\nimport SwiftUI\nfinal class DockPanel: NSPanel { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { false } }\n'+cut(t,'struct HoverTracker','final class ActionItem')+cut(h,'struct CardPlace: Equatable','/// The dock a hovered tile is in')+cut(h,'struct CardShape: Shape','/// The card in its window')+cut(g,'struct TileStyle','final class Panel'))
Q
swiftc -O -parse-as-library /tmp/cc/*.swift -o /tmp/cardcopy 2>&1 | grep error:
/tmp/cardprobe behind 1040 > /tmp/b.txt & BACK=$!; sleep 2
for v in globe globe-fillhit globe-fillhit-nomask globe-fillhit-clip globe-fillhit-drawmask globe-fillhit-nomask-early globe-fillhit-nomask; do echo "- $v"; puppet move 960 400 4; /tmp/cardcopy $v > /tmp/c.txt & C=$!; sleep 0.62; screencapture -x -R0,620,1920,460 $OUT/early-$v.png; sleep 2; puppet move 362 1050 5; sleep 0.4; puppet move 420 840 15; sleep 0.6; puppet move 798 843 20; sleep 0.5; puppet move 806 849 6; puppet scroll 806 849 40; sleep 0.6; echo "   cells $(grep -c 'cell .* in' /tmp/c.txt), names $(grep -c 'names a place' /tmp/c.txt), scrolls $(grep -c scrolled /tmp/c.txt)"; /tmp/hitmap 318 701 942 1009 12 $(grep -m1 WINDOW /tmp/c.txt | grep -oE '[0-9]+') | grep ' C = '; shot copy-$v 0 $((H-460)) $W 460; kill $C; wait $C 2>/dev/null; done
kill $BACK; wait $BACK 2>/dev/null
section end
crashes
