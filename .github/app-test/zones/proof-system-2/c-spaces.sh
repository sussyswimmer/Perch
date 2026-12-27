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
# pic NAME : clicks the picture of that window over the dock; its name stands under it
pic() { local l; l=$(puppet ax dev.perch.Perch 40 | grep -v AXMenu | grep -F "\"$1\"" | head -4); echo "$l" | sed 's/^ */    sees /'; l=$(echo "$l" | tail -1 | sed -nE 's/.* \[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/p'); [ -n "$l" ] || { echo "no picture of $1"; return 1; }; set -- $l; if [ "$4" -lt 60 ]; then puppet click $(($1+$3/2)) $(($2-70)); else puppet click $(($1+$3/2)) $(($2+$4/2)); fi; echo "clicked"; }
hover() { puppet move 960 700; sleep 0.6; puppet move 960 1078; sleep 1.2; puppet hoveron "$1" --role AXButton; sleep 0.8; puppet hoveron "$1" --role AXButton; sleep 1.8; }
# pick APP TITLE [SHOT] : its picture over the dock, then the outcome
pick() { local i R; hover "$1"; [ -n "$3" ] && shot "$3"; R=$(pic "$2"); echo "$R"; did "its picture was there and was clicked" has "$R" clicked; for i in 1 2 3 4 5 6 7 8; do at "$1" "$2" >/dev/null && break; sleep 0.4; done; sleep 0.4; saw "$2 is in front, with the keys" at "$1" "$2"; echo "    $(where)"; }
section "C3 the pictures over the dock"
for r in 1 2; do
try "from another app on desktop 2 to a window on desktop 1 ($r)"; desk 2; hand raise WinC Gamma; had "Gamma is in front" at WinC Gamma; had "this is desktop 2" eq "$(now)" "$TWO"; [ $r = 1 ] && pick WinA Marble pictures-desk || pick WinA Marble
try "from the app's window on desktop 2 to the one on desktop 1 ($r)"; desk 2; hand raise WinA Coral; had "Coral is in front" at WinA Coral; had "this is desktop 2" eq "$(now)" "$TWO"; pick WinA Marble
try "from desktop 1 to 2 ($r)"; desk 1; hand raise WinA Marble; had "Marble is in front" at WinA Marble; had "this is desktop 1" eq "$(now)" "$ONE"; pick WinA Coral
try "a window on this desktop ($r)"; desk 1; hand raise WinA Marble; hand raise WinB Beta; had "Beta is in front" at WinB Beta; pick WinA Marble
done
desk 1; docs one two; hand put TextEdit one.txt AXFullScreen true; sleep 3; where; at TextEdit one.txt >/dev/null || { hand cmdtab tab o n e >/dev/null; sleep 2.5; }
for r in 1 2; do
try "from full screen to the desktop ($r)"; had "one.txt is in front" at TextEdit one.txt; [ $r = 1 ] && pick TextEdit two.txt pictures-full || pick TextEdit two.txt
try "from the desktop to full screen ($r)"; had "two.txt is in front" at TextEdit two.txt; pick TextEdit one.txt
done
hand put TextEdit one.txt AXFullScreen false >/dev/null; sleep 2; quitall TextEdit; asks after-C3
section "C8 without Screen Recording"
quit; sudo sqlite3 "$SYS" "DELETE FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceScreenCapture'"; sudo killall tccd; killall tccd 2>/dev/null; sleep 1; start; shut; shot norecording; desk 1; puppet move 960 700
card() { hand cmdtab tab cards esc > "$T1"; grep -E ' card ' "$T1" | head -12; grep -nE " card [0-9]+( MARKED)? $1( \[|, \[|, *\[)" "$T1" | head -1 | sed -E 's/.* card ([0-9]+).*/\1/'; }
for r in 1 2; do
try "to the window on the other desktop, its name unknown ($r)"; desk 2; hand raise WinA Coral; had "Coral is in front" at WinA Coral; K=$(card WinA | tee "$OUT/cards$r.txt" | tail -1); sed 's/^/    /' "$OUT/cards$r.txt"; had "a card without a title" has "$K" '^[0-9]+$'; hand cmdtab tab "click:$K" | tail -3; for i in 1 2 3 4 5 6 7 8 9; do at WinA Marble >/dev/null && break; sleep 0.4; done; did "the switcher acted" not eq "$(hand front | cut -d'|' -f1)" none; saw "Marble is in front" at WinA Marble; where; echo "    says: $(notice)"
done
sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceScreenCapture','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd; killall tccd 2>/dev/null; sleep 1; quit
start; shut; asks after-C8
section "C7 what the Window menus say"
lim() { perl -e 'alarm shift; exec @ARGV' "$@"; }
docs one two; hand raise TextEdit one.txt; hand put TextEdit two.txt AXMinimized true >/dev/null; sleep 1; lim 15 bin/hand menuids TextEdit | grep -E 'one|two' | sed 's/^/  TextEdit: /'; lim 20 open -a Safari; sleep 6; lim 15 bin/hand menuids Safari | grep -E 'makeKey' | head -4 | sed 's/^/  Safari: /'
lim 20 open -a "Google Chrome" --args --no-first-run --no-default-browser-check; sleep 8; lim 20 bin/hand menuids "Google Chrome" > "$T1"; tail -6 "$T1" | sed 's/^/  Chrome: /'
for a in Safari "Google Chrome" TextEdit; do lim 12 osascript -e "tell application \"$a\" to quit" >/dev/null 2>&1; done
wquit WinA WinB WinC
