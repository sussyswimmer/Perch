# app: 0.19.0
# os: macos-15
# minutes: 20
. .github/app-test/zones/widgets/common.sh
section "the app's globe in a window of its own"
S=src/Sources/Perch; mkdir -p /tmp/gp; cp $S/Globe.swift $S/GlobeData.swift $S/GlobeView.swift /tmp/gp/; cp $Z/globeprobe.swift /tmp/gp/
python3 - <<'P'
t=open('src/Sources/Perch/Support.swift').read(); i=t.index('struct HoverTracker'); j=t.index('/// Hosting view for a panel of a fixed size'); open('/tmp/gp/Hover.swift','w').write('import AppKit\nimport SwiftUI\n'+t[i:j])
g=open('/tmp/gp/GlobeView.swift').read()
import os
for name,cut in {'noax':['.accessibilityElement()','.accessibilityLabel("Globe")','.accessibilityHint("Click a place to see its time. The search field below finds a city by name.")'],'nochange':['.onDisappear { wheel.stop() }']}.items():
    h=g
    for c in cut:
        assert c in h, c
        h=h.replace(c,'')
    os.makedirs('/tmp/gp-'+name,exist_ok=True); open('/tmp/gp-'+name+'/GlobeView.swift','w').write(h)
P
C="/tmp/gp/Globe.swift /tmp/gp/GlobeData.swift /tmp/gp/Hover.swift /tmp/gp/globeprobe.swift"
swiftc -O -parse-as-library $C /tmp/gp/GlobeView.swift -o /tmp/g-as-shipped 2>&1 | grep error:; swiftc -O -parse-as-library $C /tmp/gp-noax/GlobeView.swift -o /tmp/g-noax 2>&1 | grep error:
for b in as-shipped noax; do for v in plain card; do echo "- $b, $v"; /tmp/g-$b $v > /tmp/g.txt & G=$!; sleep 1.5; puppet move 500 650 5; sleep 0.3; puppet move 760 440 20; sleep 0.6; puppet move 770 450 10; sleep 0.5; puppet scroll 770 450 40; sleep 0.4; shot "globe-$b-$v" 580 280 540 340; puppet click 770 450; sleep 0.5; puppet move 500 650 10; sleep 0.4; sort /tmp/g.txt | uniq -c; kill $G; wait $G 2>/dev/null; done; done
section "in the app, slowly and in steps"
T="dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"
hint() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText' | grep -E ' \[[6-9][0-9][0-9],9[5-8][0-9] ' | grep -oE 'value="[^"]*"' | tr '\n' ' '; echo; }
lay "$T"; hover dotClock:m a0; hint; puppet move 620 900 40; sleep 0.5; puppet move 700 850 40; sleep 0.8; hint; puppet move 798 843 60; sleep 1; hint; for i in 1 2 3 4 5; do puppet move $((798+i*6)) $((843-i*4)) 6; sleep 0.3; done; hint; for i in 1 2 3; do puppet scroll 828 823 60; sleep 0.4; done; hint; shot in-app-scrolled 0 $((H-460)) $W 460
echo "after a click on the globe"; puppet click 828 823; sleep 1; puppet move 800 800 20; sleep 0.8; hint; puppet scroll 800 800 120; sleep 0.6; shot in-app-after-click 0 $((H-460)) $W 460
echo "after a drag"; puppet drag 800 840 850 840 0.6; sleep 0.8; puppet move 790 850 20; sleep 0.8; hint; puppet scroll 790 850 120; sleep 0.6; shot in-app-after-drag 0 $((H-460)) $W 460
section "the converter card"
hover timeConverter:m v0; read X Y < <(puppet center "Globe"); echo "globe at $X $Y"; puppet move $X $Y 30; sleep 0.8; hint; puppet scroll $X $Y 120; sleep 0.6; shot converter-globe 0 $((H-460)) $W 460
section end
crashes
