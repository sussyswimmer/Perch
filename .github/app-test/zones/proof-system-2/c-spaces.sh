# Windows on another desktop and in full screen: the switcher and the pictures over the dock.
where() { echo "$(hand spaces | tail -1), $(hand front)"; }
at() { local f a t i j r; f=$(hand front); echo "$(where)"; IFS='|' read -r a t i j r <<< "$f"; [ "$a" = "$1" ] && [ "$t" = "$2" ] && [ "$i" = "$j" ]; }
atid() { local f a t i j r; f=$(hand front); echo "$(where)"; IFS='|' read -r a t i j r <<< "$f"; [ "$a" = "$1" ] && [ "$i" = "$2" ] && [ "$j" = "$2" ]; }
now() { hand spaces | tail -1 | sed 's/.* now //'; }
desk() { hand space left; hand space left; hand space left; [ "$1" = 2 ] && hand space right; sleep 0.4; }
# reach APP TITLE letters... : the switcher with these letters
reach() { local a="$1" t="$2" R; shift 2; R=$(hand cmdtab tab "$@" | grep marked | tail -1); echo "    $R"; did "the card of $t was chosen" has "$R" "$t"; local i; for i in 1 2 3 4 5 6 7 8; do at "$a" "$t" >/dev/null && break; sleep 0.4; done; sleep 0.5; saw "$a $t is in front, with the keys" at "$a" "$t"; echo "    $(where)"; }
notice() { puppet ax dev.perch.Perch 40 | grep AXStaticText | grep -E 'cannot go to|on another desktop' | sed -E 's/.*value="//; s/".*//' | sort -u | tr '\n' ' '; }

section "C1 one app with windows on two desktops"
wquit WinA WinB WinC; wopen WinA "Marble:100,100,700,500"; wopen WinB "Beta:200,300,520,360"; M=$(hand id WinA Marble)
[ "$(hand spaces | tail -1 | grep -oE ' [0-9]+' | wc -l | tr -d ' ')" -ge 3 ] || { open -a "Mission Control"; sleep 2; puppet move 960 5; sleep 1; AXAPP=com.apple.dock puppet axpress "add desktop"; sleep 1; puppet key esc; sleep 1; puppet move 960 700; }
hand space right; ONE=0; TWO=$(now); wopen WinC "Gamma:1000,300,500,400"; pkill -USR1 -x WinA; sleep 1; CO=$(hand list | grep 'WinA "Coral"' | cut -d' ' -f1); desk 1; ONE=$(now); hand spaces; echo "desktops $ONE and $TWO, Marble $M, Coral $CO"
for r in 1 2; do
try "from another app to the window on the other desktop ($r)"; desk 2; hand raise WinC Gamma; had "Gamma is in front, on desktop 2" at WinC Gamma; had "this is desktop 2" eq "$(now)" "$TWO"; reach WinA Marble m a r b l e
try "from the app's window here to the one there ($r)"; desk 2; hand raise WinA Coral; had "Coral is in front" at WinA Coral; had "this is desktop 2" eq "$(now)" "$TWO"; reach WinA Marble m a r b l e
try "the same from desktop 1 to 2 ($r)"; desk 1; hand raise WinA Marble; had "Marble is in front" at WinA Marble; had "this is desktop 1" eq "$(now)" "$ONE"; reach WinA Coral c o r a l
done
try "--switcher-go"; desk 2; hand raise WinA Coral; had "Coral is in front" at WinA Coral; "$P" --switcher-go "$M"; G=$?; sleep 1.5; saw "it exits 0" eq $G 0; saw "Marble is in front" at WinA Marble
section "C2 full screen"
desk 1; wopen WinD "Delta:300,300,700,500" "Small:400,350,500,300"; hand put WinD Delta AXFullScreen true; sleep 3; where
for r in 1 2; do
try "to the full screen window ($r)"; desk 1; hand raise WinD Small; had "Small is in front" at WinD Small; reach WinD Delta d e l t a; [ $r = 1 ] && shot fullscreen
try "from full screen to the app's other window ($r)"; had "Delta is in front" at WinD Delta; reach WinD Small s m a l l
done
desk 1; docs one two; hand put TextEdit one.txt AXFullScreen true; sleep 3
for r in 1 2; do
try "TextEdit, from full screen to its other document ($r)"; [ $r = 1 ] && { hand front | grep -q one.txt || hand cmdtab tab o n e >/dev/null; sleep 2; }; had "one.txt is in front" at TextEdit one.txt; reach TextEdit two.txt t w
try "TextEdit, from the desktop to the full screen document ($r)"; had "two.txt is in front" at TextEdit two.txt; reach TextEdit one.txt o n e
done
section "C3 the pictures over the dock"
hover() { puppet hoveron "$1" --role AXButton >/dev/null; sleep 1.8; }
try "from full screen to the desktop, by a picture"; had "one.txt is in front" at TextEdit one.txt; puppet move 960 1078; sleep 1.2; hover TextEdit; shot pictures-full; PIC=$(puppet clickon two.txt 2>&1); echo "    $PIC"; did "its picture was there" has "$PIC" clickon; sleep 2.5; saw "two.txt is in front" at TextEdit two.txt; where
try "from the desktop to full screen, by a picture"; had "two.txt is in front" at TextEdit two.txt; hover TextEdit; shot pictures; PIC=$(puppet clickon one.txt 2>&1); echo "    $PIC"; did "its picture was there" has "$PIC" clickon; sleep 2.5; saw "one.txt is in front" at TextEdit one.txt; where
hand put TextEdit one.txt AXFullScreen false >/dev/null; sleep 2; quitall TextEdit; desk 1; docs one; desk 2; hand raise WinC Gamma; open -a TextEdit ~/docs/two.txt; sleep 2; where; hand mins TextEdit
for r in 1 2; do
try "from desktop 2 to a document on desktop 1, by a picture ($r)"; desk 2; hand raise TextEdit two.txt; had "two.txt is in front" at TextEdit two.txt; had "one.txt is not on this desktop" not has "$(hand list)" one.txt; hover TextEdit; [ $r = 1 ] && shot pictures-desk; PIC=$(puppet clickon one.txt 2>&1); did "its picture was there" has "$PIC" clickon; sleep 2.5; saw "one.txt is in front" at TextEdit one.txt; where
try "and back ($r)"; hand raise TextEdit one.txt; had "one.txt is in front" at TextEdit one.txt; had "two.txt is not on this desktop" not has "$(hand list)" two.txt; hover TextEdit; PIC=$(puppet clickon two.txt 2>&1); did "its picture was there" has "$PIC" clickon; sleep 2.5; saw "two.txt is in front" at TextEdit two.txt; where
done
section "C4 one in the Dock while a document is on the other desktop"
defaults write $D windows.dockMinimize -bool true; restart; closewin; desk 1; hand put TextEdit one.txt AXMinimized true >/dev/null; sleep 1; hand raise WinB Beta
try "a click with one in the Dock and one on the other desktop"; had "one.txt is in the Dock" has "$(hand mins TextEdit)" 'one.txt=1'; had "WinB is in front" infront WinB; tile TextEdit; sleep 2.5; where; hand mins TextEdit; did "TextEdit came forward" infront TextEdit; saw "one.txt stays in the Dock" has "$(hand mins TextEdit)" 'one.txt=1'
defaults write $D windows.dockMinimize -bool false; quitall TextEdit; wquit WinD
section "C5 windows with one name, hidden ones, ones in the Dock"
wopen WinU --more Untitled "Untitled:150,200,600,400"; desk 1; hand raise WinU Untitled; U1=$(hand list | grep 'WinU "Untitled"' | head -1 | cut -d' ' -f1); desk 2; pkill -USR1 -x WinU; sleep 1; U2=$(hand list | grep 'WinU "Untitled"' | cut -d' ' -f1 | grep -vx "$U1" | head -1); echo "Untitled $U1 and $U2"; where
desk 2; hand raise WinU Untitled; try "two windows of one name, the one on the other desktop"; had "there are two" test -n "$U1" -a -n "$U2"; had "one of them is in front" at WinU Untitled; I=$(hand front | cut -d'|' -f3); [ "$I" = "$U1" ] && O=$U2 || O=$U1; S=$(date +%s); "$P" --switcher-go "$O"; sleep 0.5; for i in $(seq 1 12); do atid WinU "$O" >/dev/null && break; sleep 0.3; done; echo "    after $(($(date +%s)-S)) s"; saw "the other one is in front" atid WinU "$O"
try "a hidden app"; desk 1; hand raise WinB Beta; osascript -e 'tell application "System Events" to set visible of process "WinB" to false' >/dev/null; hand raise WinA Marble; had "WinB is hidden" eq "$(hand hidden WinB)" true; reach WinB Beta b e t a; saw "without a notice" eq "$(notice)" ""
try "a window in the Dock"; hand put WinB Beta AXMinimized true >/dev/null; sleep 1; hand raise WinA Marble; had "Beta is in the Dock" eq "$(st WinB)" 1; reach WinB Beta b e t a
section "C6 an app without a Window menu"
wopen WinN --plain --more Onyx "Pearl:150,200,600,400"; desk 1; hand raise WinN Pearl; desk 2; pkill -USR1 -x WinN; sleep 1; hand raise WinN Onyx; where
try "no way to the window on the other desktop"; hand raise WinN Onyx; had "Onyx is in front" at WinN Onyx; had "this is desktop 2" eq "$(now)" "$TWO"; R=$(hand cmdtab tab p e a r l | grep marked | tail -1); echo "    $R"; did "the card of Pearl was chosen" has "$R" Pearl; for i in 1 2 3 4 5 6; do NO=$(notice); [ -n "$NO" ] && break; sleep 0.4; done; shot notice; echo "    says: $NO"; where; at WinN Pearl >/dev/null && echo "NOTE macOS went there after all" || { saw "Perch says that it cannot" has "$NO" 'cannot go to that window'; saw "nothing else came forward" at WinN Onyx; }
wquit WinN WinU
section "C7 what the Window menus say"
docs one two; hand menuids TextEdit | grep -E 'one|two|id (make|perform|arrange)' | head; open -a Safari; sleep 5; hand menuids Safari | grep -E 'id (make|perform|arrange)' | head -6; open -a "Google Chrome" --args --no-first-run --no-default-browser-check; sleep 6; hand menuids "Google Chrome" | tail -12; quitall Safari "Google Chrome" TextEdit
section "C8 without Screen Recording"
quit; sudo sqlite3 "$SYS" "DELETE FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceScreenCapture'"; sudo killall tccd; killall tccd 2>/dev/null; sleep 1; start; closewin; shot norecording; desk 1; puppet move 960 700
card() { hand cmdtab tab cards esc > "$T1"; grep -E ' card ' "$T1" | head -12; grep -nE " card [0-9]+( MARKED)? $1( \[|, \[|, *\[)" "$T1" | head -1 | sed -E 's/.* card ([0-9]+).*/\1/'; }
for r in 1 2; do
try "to the window on the other desktop, its name unknown ($r)"; desk 2; hand raise WinA Coral; had "Coral is in front" at WinA Coral; K=$(card WinA | tee "$OUT/cards$r.txt" | tail -1); sed 's/^/    /' "$OUT/cards$r.txt"; had "a card without a title" has "$K" '^[0-9]+$'; hand cmdtab tab "click:$K" | tail -3; for i in 1 2 3 4 5 6 7 8 9; do at WinA Marble >/dev/null && break; sleep 0.4; done; did "the switcher acted" not eq "$(hand front | cut -d'|' -f1)" none; saw "Marble is in front" at WinA Marble; where; echo "    says: $(notice)"
done
sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceScreenCapture','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd; killall tccd 2>/dev/null
wquit WinA WinB WinC
