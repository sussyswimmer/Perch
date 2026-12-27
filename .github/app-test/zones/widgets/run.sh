# app: 0.19.0
# os: macos-26 macos-15
# minutes: 15
. .github/app-test/zones/widgets/common.sh
export TERM=xterm
sw_vers | tr '\n' ' '; echo
swiftc -O $Z/cardprobe.swift -o /tmp/cardprobe 2>&1 | grep error:
quit || force
section "a small panel, five points for each way of building it"
for v in app fillhit fillshape filltap faint takesall app; do echo "- $v"; /tmp/cardprobe behind > /tmp/b.txt & B=$!; sleep 1.5; /tmp/cardprobe card $v > /tmp/c.txt & C=$!; sleep 1.8
  for q in "glyph 750 350" "beside-glyph 736 336" "surface 640 500" "globe 760 450" "outside-card 1000 400"; do set -- $q; : > /tmp/b.txt; N0=$(wc -l < /tmp/c.txt); puppet move $2 $3 6; sleep 0.3; puppet click $2 $3; sleep 0.5; echo "   $1: $(tail -n +$((N0+1)) /tmp/c.txt | grep CARD | tr '\n' ' ') $(tr -d '\0' < /tmp/b.txt | grep BEHIND | sort | uniq -c | tr -s ' ' | tr '\n' ' ')"; done
  shot probe-$v 300 200 1100 700; kill $C $B; wait $C $B 2>/dev/null; done
section "size of the views in the open clock card"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
lay "dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"; hover dotClock:m a0
N=$(puppet windows Perch | grep 'layer 21' | grep -oE '#[0-9]+' | tr -d '#'); puppet move 798 843 20; sleep 0.6
printf '%s\n' "expr -l objc -O -- (NSString *)[[(NSWindow *)[(NSApplication *)[NSApplication sharedApplication] windowWithWindowNumber:$N] contentView] _subtreeDescription]" detach quit > $OUT/ask1.txt
guard 90 sudo lldb -p $(pid) --batch -s $OUT/ask1.txt > $OUT/views.txt 2>&1
G=$(grep -oE 'Tracker7Tracker 0x[0-9a-f]+' $OUT/views.txt | head -1 | awk '{print $2}'); C=$(grep -oE '12TrackingView 0x[0-9a-f]+' $OUT/views.txt | sed -n 2p | awk '{print $2}'); Z=$(grep -oE '12TrackingView 0x[0-9a-f]+' $OUT/views.txt | tail -1 | awk '{print $2}')
echo "globe pointer $G, city cell $C, globe wheel $Z"
: > $OUT/ask2.txt
for v in $G $Z $C; do for k in frame visibleRect trackingAreas; do echo "expr -l objc -O -- (id)[(id)$v valueForKey:@\"$k\"]" >> $OUT/ask2.txt; done
for k in frame visibleRect clipsToBounds; do echo "expr -l objc -O -- (id)[(id)[(id)$v superview] valueForKey:@\"$k\"]" >> $OUT/ask2.txt; echo "expr -l objc -O -- (id)[(id)[(id)[(id)$v superview] superview] valueForKey:@\"$k\"]" >> $OUT/ask2.txt; done; done
printf '%s\n' detach quit >> $OUT/ask2.txt
guard 90 sudo lldb -p $(pid) --batch -s $OUT/ask2.txt 2>&1 | grep -A3 '^(lldb) expr' | cut -c1-300
alive; shot a1 0 $((H-460)) $W 460
section end
crashes
