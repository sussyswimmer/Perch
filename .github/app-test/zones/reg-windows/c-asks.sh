# Command-Tab and the preview over the dock with windows in the Dock and of a hidden app, then macOS's questions about the screen
section "C windows in the Dock and of a hidden app: does macOS ask about the screen"
AXPERCH="/Applications/Perch.app/Contents/MacOS/Perch"; AW="file://$APPS/Asker.app/"
clearq() { killall UserNotificationCenter 2>/dev/null; sleep 0.4; }
pics() { grep -c approveOnStreamStart "$OUT/replayd.log"; }
names() { puppet ax com.apple.UserNotificationCenter 40 2>/dev/null | grep -oE '“[^”]+” is requesting' | sed 's/ is requesting//'; }
by() { names | grep -c "$1"; }
cards_() { puppet windows UserNotificationCenter 2>/dev/null | grep -c .; }
# state LIST : what macOS remembers of having asked for Perch and for the app of this test. asked-5: a person who said yes 5 days ago
state() { local w t; killall -9 replayd 2>/dev/null; sleep 0.4; for w in "$AXPERCH" $D "$AW" test.Asker; do python3 $Z/approval.py "$1" "$w"; done; pgrep -x replayd >/dev/null && { killall -9 replayd; sleep 0.4; }; t=$(date +%s); screencapture -x "$HOME/warm.png"; echo "    the capture service is up again after $(($(date +%s) - t)) s"
  # this first picture is one of the test itself, and macOS asks about it as about "unknown": that question goes away before anything is counted
  sleep 1.5; for t in 1 2 3 4 5 6; do [ "$(cards_)" = 0 ] && break; echo "    put away: $(names | tr '\n' ' ')"; clearq; sleep 0.8; done; }
hidden() { hand hide "$1" "$2" >/dev/null; sleep 0.8; } # hidden APP true|false
dock_() { local a=$1 v=$2 t; shift 2; for t in "$@"; do hand put $a "$t" AXMinimized $v >/dev/null; sleep 0.3; done; sleep 0.8; }
# over APP [PICTURE] : the pointer on its icon in the dock of Perch, and which windows the preview shows
over() { puppet move 960 700; sleep 0.6; puppet move 960 1078; sleep 1.1; puppet hoveron "$1" --role AXButton >/dev/null; sleep 0.7; puppet hoveron "$1" --role AXButton >/dev/null; sleep 1.8; PANE=$(puppet ax $D 40 | grep -v AXMenu | grep -oE '"(Marble|Coral|Slate|Pane [0-9]|Kept one|Kept two)"' | sort -u | tr '\n' ' '); [ -n "$2" ] && shot "$2"; puppet move 960 700; sleep 0.8; echo "    preview of $1: $PANE"; }
mk Asker asker "<key>LSUIElement</key><true/>"
sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceScreenCapture','test.Asker',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 1
( sudo log stream --level debug --style compact --predicate 'process == "replayd" AND (eventMessage CONTAINS "SCAlert" OR eventMessage CONTAINS "acknowledge")' 2>/dev/null | awk '{ print substr($0, 1, 260); fflush() }' > "$OUT/replayd.log" ) &
quit || force; wquit WinA WinM WinB; clearq; state asked-5
wopen WinB "Beta:200,300,520,360"; wopen WinH "Hid:300,300,500,400" "Hid two:500,350,500,400"; wopen WinK "Kept one:900,300,500,400" "Kept two:1100,400,500,400"; hand raise WinB Beta >/dev/null
try "whether questions can be counted on this Mac: an app that does ask for such pictures"; COUNTS=""; dock_ WinH true "Hid" "Hid two"; hidden WinK true
had "two windows are in the Dock" eq "$(st WinH)" 11; had "the other app is hidden" eq "$(hand hidden WinK)" true; had "no question stands" eq "$(cards_)" 0; LP=$(pics)
AL="$OUT/asker.txt"; open -n -a "$APPS/Asker.app" --args --log "$AL" win:WinH win:WinK; sleep 5; grep "window" "$AL" | cut -c1-160 | sed 's/^/    /'; pkill -x Asker; sleep 2; AQ=$(by Asker); dock_ WinH false "Hid" "Hid two"; hidden WinK false; sleep 2; AB=$(by Asker); LOOKS=$(($(pics) - LP)); shot asker
echo "COUNT the app of this test: $(grep -c 'BEGIN window' "$AL") pictures asked for, $(grep -c 'END window.*worked' "$AL") came, $LOOKS looks noted by macOS, $AQ questions once it had ended, $AB once the windows were back, $(cards_) cards"
did "four pictures were asked for" eq "$(grep -c 'BEGIN window' "$AL")" 4; did "macOS asked, so its questions can be counted" test "$AB" -ge 1 && COUNTS=yes
wquit WinH; clearq; state asked-5
WINS_=("Marble:300,200,700,500" "Slate:700,420,700,480" "Pane 1:340,240,600,400" "Pane 2:380,280,600,400" "Pane 3:420,320,600,400" "Pane 4:460,360,600,400" "Pane 5:500,400,600,400" "Coral:800,300,500,400")
wopen WinA "${WINS_[@]}"; tilekeys; defaults write $D showRunning -bool true; start; shut; sleep 1
section "C2 Perch with five of eight windows in the Dock and another app hidden"
dock_ WinA true "Slate" "Pane 1" "Pane 2" "Pane 3" "Pane 4"; hidden WinK true; hand raise WinB Beta >/dev/null; sleep 0.5; LP=$(pics)
try "Command-Tab and the preview over the dock, then Perch quits and the windows come back"; had "five are in the Dock" eq "$(st WinA | tr -d 0)" 11111; had "the other app is hidden" eq "$(hand hidden WinK)" true; had "no question stands" eq "$(cards_)" 0
over WinA pane-docked; saw "the preview shows the windows" has "$PANE" 'Marble.*Slate'; over WinK pane-hidden; hand cmdtab tab sleep:1.5 cards shot:switch-docked esc | tee "$T1" | cut -c1-150; saw "the switcher shows the cards" has "$(cat "$T1")" 'card [0-9]+.*Slate'; saw "those of the hidden app too" has "$(cat "$T1")" 'card [0-9]+.*(Kept|WinK)'
hand cmdtab tab p a n e sleep:1 shot:switch-typed esc >/dev/null; hand cmdtab tab m a r esc >/dev/null; LQ=$(($(pics) - LP)); [ "${LOOKS:-0}" = 0 ] || did "macOS noted looks of Perch" test "$LQ" -ge 6
did "five are still in the Dock, the app still hidden" eq "$(st WinA | tr -d 0) $(hand hidden WinK)" "11111 true"; QA=$(by Perch); quit; sleep 4; QC=$(by Perch); dock_ WinA false "Slate" "Pane 1" "Pane 2" "Pane 3" "Pane 4"; hidden WinK false; sleep 3; QD=$(by Perch); did "the windows are back" eq "$(st WinA | tr -d 0)$(hand hidden WinK)" false; did "questions can be counted on this Mac" test "$COUNTS"
echo "COUNT Perch: $LQ looks, $QA questions of Perch before it quit, $QC after, $QD once the windows were back, $(cards_) cards of any app $(names | sort | uniq -c | tr -s ' \n' ' ')"; shot quit-docked; saw "no question of Perch stands" eq "$QA $QC $QD" "0 0 0"
clearq; state rig; start; shut
try "after that the preview over the dock"; hand raise WinB Beta >/dev/null; had "none is in the Dock" not has "$(st WinA)" 1; over WinA pane-back; saw "it has all eight windows" eq "$(echo "$PANE" | grep -oE '"[^"]+"' | wc -l | tr -d ' ')" 8
try "Command-Tab to a window in the Dock"; dock_ WinA true "Slate" "Coral"; hand raise WinB Beta >/dev/null; sleep 0.4; had "Slate is in the Dock" has "$(hand mins WinA)" 'Slate=1'; had "WinB is in front" at WinB Beta; R=$(hand cmdtab tab s l a t); echo "$R" | grep marked | tail -1; saw "its card is there and was chosen" has "$R" 'marked .*Slate'; saw "it is back, in front, with the keys" soonat WinA Slate; saw "it is out of the Dock, the other one is not" has "$(hand mins WinA)" 'Coral=1.*Slate=0'; saw "what is typed goes there" typed WinA; shot tab-docked
try "Command-Tab to a hidden app"; hidden WinK true; hand raise WinB Beta >/dev/null; sleep 0.4; had "it is hidden" eq "$(hand hidden WinK)" true; had "WinB is in front" at WinB Beta; R=$(hand cmdtab tab k e p t); echo "$R" | grep marked | tail -1; saw "a card of it is there and was chosen" has "$R" 'marked .*(Kept|WinK)'; sleep 0.6; saw "it is there again" eq "$(hand hidden WinK)" false; saw "it is in front" infront WinK; saw "what is typed goes there" typed WinK; shot tab-hidden
sudo pkill -f "log stream"; defaults delete $D showRunning 2>/dev/null; wquit WinA WinB WinK; restart; shut
