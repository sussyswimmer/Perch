# app: 0.19.0
# os: macos-15
# minutes: 15
. .github/app-test/zones/widgets/common.sh
export TERM=xterm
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
