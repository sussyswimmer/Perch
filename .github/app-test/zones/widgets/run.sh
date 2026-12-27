# app: 0.19.0
# os: macos-15
# minutes: 15
. .github/app-test/zones/widgets/common.sh
nosettings() { osascript -e 'tell application "System Events" to tell process "Perch" to click (first button of window "Perch Settings" whose subrole is "AXCloseButton")' 2>&1 | head -1; sleep 0.6; }
section "views of the open clock card"
defaults write $D world.cities -string "Europe/Oslo|Oslo|59.92|10.75,Europe/London|London|51.50|-0.12,America/New_York|New York|40.75|-73.98,Asia/Tokyo|Tokyo|35.69|139.75"
lay "dotClock:m,date:m,weather:m,timeConverter:m,cpu:m,ram:c,network:c,disk:c,events:m,digitalClock:c,monthGrid:c,daysLeft:c,topCPU:m"; nosettings; hover dotClock:m a0
N=$(puppet windows Perch | grep 'layer 21' | grep -oE '#[0-9]+' | tr -d '#'); puppet move 798 843 20; sleep 0.6; echo "card window $N, globe $(puppet center Globe)"
cat > /tmp/l.txt <<L
expr -l objc -O -- (NSString *)[[(NSWindow *)[(NSApplication *)[NSApplication sharedApplication] windowWithWindowNumber:$N] contentView] _subtreeDescription]
detach
quit
L
guard 90 sudo lldb -p $(pid) --batch -s /tmp/l.txt 2>&1 | grep -v '^(lldb)' | cut -c1-260 | head -120
alive; shot a1 0 $((H-460)) $W 460
section "the arrows of the date card, for the record"
hover date:m c0; puppet clickon "The month after"; sleep 0.5; puppet ax $D 14 | grep -oE 'AXStaticText value="(JAN|DEC)"'
section end
crashes
