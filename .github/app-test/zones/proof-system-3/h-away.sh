# Without Screen Recording no window has a name: the switcher across two desktops, and a click in the dock.
where() { echo "$(hand spaces | tail -1), $(hand front)"; }
at() { local f a t i j r; f=$(hand front); echo "$(where)"; IFS='|' read -r a t i j r <<< "$f"; [ "$a" = "$1" ] && [ "$t" = "$2" ] && [ "$i" = "$j" ]; }
now() { hand spaces | tail -1 | sed 's/.* now //'; }
desk() { hand space left; hand space left; hand space left; [ "$1" = 2 ] && hand space right; sleep 0.4; }
notice() { puppet ax dev.perch.Perch 40 | grep AXStaticText | grep -E 'cannot go to|on another desktop' | sed -E 's/.*value="//; s/".*//' | sort -u | tr '\n' ' '; }
st() { hand mins "$1" | grep -oE '=[01]' | tr -d '=\n'; }                 # 1 for each window in the Dock, by title
tile() { puppet clickon "$1" --role AXButton; sleep 0.4; }
quitall() { local a; for a in "$@"; do osascript -e "tell application \"$a\" to quit" >/dev/null 2>&1; done; sleep 0.8; }
mkdir -p ~/docs; for n in one two three four five; do echo $n > ~/docs/$n.txt; done
docs() { local n f=(); for n in "$@"; do f+=("$HOME/docs/$n.txt"); done; open -a TextEdit "${f[@]}"; until_ $# doccount; sleep 0.8; }
doccount() { hand mins TextEdit | grep -oE '=[01]' | grep -c .; }
section "S1 two desktops"
defaults write $D showRunning -bool true; defaults write $D windows.dockMinimize -bool true; tilekeys; start; shut
wquit WinA WinB WinC; wopen WinA "Marble:100,100,700,500"; wopen WinB "Beta:200,300,520,360"; M=$(hand id WinA Marble)
[ "$(hand spaces | tail -1 | grep -oE ' [0-9]+' | wc -l | tr -d ' ')" -ge 3 ] || { open -a "Mission Control"; sleep 2; puppet move 960 5; sleep 1; AXAPP=com.apple.dock puppet axpress "add desktop"; sleep 1; puppet key esc; sleep 1; puppet move 960 700; }
hand space right; ONE=0; TWO=$(now); wopen WinC "Gamma:1000,300,500,400"; pkill -USR1 -x WinA; sleep 1; CO=$(hand list | grep 'WinA "Coral"' | cut -d' ' -f1); desk 1; ONE=$(now); hand spaces; echo "desktops $ONE and $TWO, Marble $M, Coral $CO"
section "S2 without Screen Recording"
quit; sudo sqlite3 "$SYS" "DELETE FROM access WHERE client='dev.perch.Perch' AND service='kTCCServiceScreenCapture'"; sudo killall tccd; killall tccd 2>/dev/null; sleep 1; start; shut; shot norecording; docs one two three; desk 1; puppet move 960 700
# the last card of the app: its other window. The first card is the window in front.
card() { hand cmdtab tab cards esc > "$T1"; grep -E ' card ' "$T1" | head -12; grep -E " card [0-9]+( MARKED)? $1(,? *\[)" "$T1" | tail -1 | sed -E 's/.* card ([0-9]+).*/\1/'; }
goes() { local i; for i in 1 2 3 4 5 6 7 8 9; do at "$1" "$2" >/dev/null && break; sleep 0.4; done; }
for r in 1 2; do
try "to the window on desktop 1, no window has a name ($r)"; desk 2; hand raise WinA Coral; had "Coral is in front" at WinA Coral; K=$(card WinA | tee "$OUT/cards$r.txt" | tail -1); sed 's/^/    /' "$OUT/cards$r.txt"; had "another card of the app, not the first" has "$K" '^[1-9][0-9]*$'; hand cmdtab tab "click:$K" | tail -3; goes WinA Marble; did "the switcher acted" not eq "$(hand front | cut -d'|' -f1)" none; saw "Marble is in front" at WinA Marble; where; echo "    says: $(notice)"
try "to the window on desktop 2, no window has a name ($r)"; desk 1; hand raise WinA Marble; had "Marble is in front" at WinA Marble; K=$(card WinA | tail -1); had "another card of the app, not the first" has "$K" '^[1-9][0-9]*$'; hand cmdtab tab "click:$K" | tail -3; goes WinA Coral; did "the switcher acted" not eq "$(hand front | cut -d'|' -f1)" none; saw "Coral is in front" at WinA Coral; where; echo "    says: $(notice)"
done
desk 1; hand raise TextEdit one.txt; sleep 0.5
for r in 1 2; do
try "three documents, two clicks in the dock ($r)"; had "TextEdit is in front" infront TextEdit; had "all three are open" eq "$(st TextEdit)" 000; tile TextEdit; until_ 111 st TextEdit >/dev/null; did "all three are in the Dock" eq "$(st TextEdit)" 111; tile TextEdit; sleep 1.5; did "something came back" has "$(st TextEdit)" 0; saw "the second click brings all three back" eq "$(st TextEdit)" 000; [ $r = 1 ] && shot no-recording-back; hand raise TextEdit one.txt; sleep 0.4
done
quitall TextEdit; wquit WinA WinB WinC
sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceScreenCapture','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd; killall tccd 2>/dev/null; sleep 1; quit
defaults write $D windows.dockMinimize -bool false
