# The edge tiling of macOS that Perch switches off: what is there after Perch ended, in every way it can end.
WM=com.apple.WindowManager; E=EnableTilingByEdgeDrag; TE=EnableTopTilingByEdgeDrag
two() { echo "$(defaults read $WM $E 2>/dev/null || echo unset)/$(defaults read $WM $TE 2>/dev/null || echo unset)"; }
tset() { local k v; for k in $E $TE; do v="$1"; shift; if [ "$v" = unset ]; then defaults delete $WM $k 2>/dev/null; else defaults write $WM $k -bool "$v"; fi; done; return 0; }
flag() { defaults read $D tiling.turnedOffSystem 2>/dev/null || echo unset; }
# upto SECONDS WANT command... : waits until the command prints that
upto() { local i s="$1" w="$2" o; shift 2; for i in $(seq 1 $((s*2))); do o=$("$@"); [ "$o" = "$w" ] && return 0; sleep 0.5; done; echo "[$o], wanted [$w]"; return 1; }
fresh() { quit; tset "$1" "$2"; off tiling.turnedOffSystem tiling.systemBefore; }
turnoff() { pane Windows; press "Turn It Off for Me"; sleep 0.5; }
kept() { ls "$SUP" | grep -E "defaults-restore|tweaks-restore" | tr '\n' ' '; }
copies() { pgrep -x Perch | wc -l | tr -d ' '; }

section "T1 Perch ends suddenly"
for pair in "unset unset" "true false"; do read -r a b <<< "$pair"; WANT=$(echo "$a/$b" | sed 's/true/1/;s/false/0/')
try "it was $WANT, Turn It Off for Me, then kill -9"; fresh $a $b; had "it is $WANT" eq "$(two)" "$WANT"; start; turnoff; [ "$a" = unset ] && shot tiles-off
had "Perch switched it off" eq "$(two)" 0/0; had "the option is on" eq "$(flag)" 1; echo "  kept: $(kept)"; force; did "Perch is gone" not alive
saw "macOS has it as it was, without Perch" upto 10 "$WANT" two; sleep 0.5; saw "nothing is left in the folder of Perch" eq "$(kept)" ""
try "it was $WANT, Perch is opened again and quits"; had "it is as it was" eq "$(two)" "$WANT"; start; closewin; had "Perch took it again" eq "$(two)" 0/0; quit; did "Perch is gone" not alive
saw "it is as it was" upto 4 "$WANT" two; sleep 3; saw "and stays so" eq "$(two)" "$WANT"
done

section "T2 a window dragged to the edge, without Perch"
mkapp "$HOME/Tools/ProbeEdge.app" com.probe.edge; open "$HOME/Tools/ProbeEdge.app"; sleep 2
size4() { echo "$1" | awk '{print $3 "x" $4}'; }
# edge TIMES: drags the window to the left edge, again while it keeps its size, and says where it is then
edge() { local i f; for i in $(seq 1 "$1"); do "$T/probe" --put com.probe.edge 303 207 701 503; sleep 0.8; puppet drag 660 220 0 500 0.8 1; sleep 1.5; f=$("$T/probe" --frame com.probe.edge); [ "$(size4 "$f")" = 701x503 ] || break; done; echo "$f"; }
try "the tiling of macOS works again after a sudden end"; quit; tset false false; sleep 1; F0=$(edge 2); echo "  switched off: $F0"; had "with it off the window keeps its size" eq "$(size4 "$F0")" 701x503
fresh unset unset; sleep 1; F1=$(edge 4); echo "  never touched: $F1"; had "with it on macOS tiles the window" not eq "$(size4 "$F1")" 701x503
start; turnoff; had "Perch switched it off" eq "$(two)" 0/0; force; did "Perch is gone" not alive; upto 10 unset/unset two; sleep 1; F2=$(edge 4); echo "  after the sudden end: $F2"; shot tiled
saw "macOS tiles the window as before" eq "$F2" "$F1"
pkill -f ProbeEdge.app

section "T3 Turn It Back On, opened again at once, two copies"
try "Turn It Back On"; fresh unset unset; start; turnoff; had "it is off" eq "$(two)" 0/0; press "Turn It Back On"; did "the option is off" upto 3 0 flag; saw "macOS has it as it was" eq "$(two)" unset/unset; quit; saw "also after Perch quit" eq "$(two)" unset/unset
try "opened again in the moment after a sudden end"; fresh unset unset; start; turnoff; had "it is off" eq "$(two)" 0/0; P1=$(pid); kill -9 "$P1"; sleep 0.3; start; did "another Perch runs" not eq "$(pid)" "$P1"; alive || void "none runs"; sleep 5
saw "it stays off under the new one" eq "$(two)" 0/0; quit; saw "as it was after that one quit" upto 4 unset/unset two
try "two copies of Perch, one quits"; fresh unset unset; start; turnoff; had "it is off" eq "$(two)" 0/0; P1=$(pid); open -n -a /Applications/Perch.app; sleep 6; had "two run" eq "$(copies)" 2; P2=$(pgrep -x Perch | grep -vx "$P1" | head -1)
"$T/probe" --quit "$P1"; for i in $(seq 1 20); do kill -0 "$P1" 2>/dev/null || break; sleep 0.5; done; did "the first is gone" not kill -0 "$P1"; did "the second runs" kill -0 "$P2"; sleep 3
saw "it stays off for the second" eq "$(two)" 0/0; [ -n "$P2" ] && kill -9 "$P2"; saw "as it was after that one ended suddenly" upto 10 unset/unset two; pkill -9 -x Perch

section "T4 changed by hand in the meantime"
try "switched on by hand while Perch runs"; fresh unset unset; start; turnoff; closewin; had "it is off" eq "$(two)" 0/0; had "the option is on" eq "$(flag)" 1; defaults write $WM $E -bool true; did "Perch saw it" upto 10 0 flag
saw "what was set by hand stays, the other is as it was" eq "$(two)" 1/unset; force; sleep 6; saw "also after a sudden end" eq "$(two)" 1/unset
try "switched on by hand, and Perch ends before it looks"; fresh unset unset; start; turnoff; closewin; had "it is off" eq "$(two)" 0/0; P1=$(pid); defaults write $WM $E -bool true; kill -9 "$P1"; sleep 0.5; did "Perch is gone" not alive; sleep 7; saw "it stays as set by hand" eq "$(two)" 1/unset
try "switched off by hand while Perch is closed"; fresh unset unset; start; turnoff; had "it is off" eq "$(two)" 0/0; force; had "it came back" upto 10 unset/unset two; tset false false; start; sleep 1; did "Perch runs" alive
saw "Perch no longer counts it as its own" eq "$(flag)" 0; quit; saw "it stays off" eq "$(two)" 0/0

section "T5 the note of 0.19.0, and the other settings Perch changes"
try "0.19.0 had ended suddenly, then this version"; fresh false false; on tiling.turnedOffSystem; defaults write $D tiling.systemBefore -dict $E -bool true $TE -bool true; had "the note is there" defaults read $D tiling.systemBefore
start; closewin; did "the note is used up" not defaults read $D tiling.systemBefore; saw "it is off while Perch runs" eq "$(two)" 0/0; force; saw "and on after a sudden end" upto 10 1/1 two
three() { echo "$(defaults -currentHost read com.apple.coreservices.useractivityd ClipboardSharingEnabled 2>/dev/null || echo unset) $(defaults read NSGlobalDomain NSDragAndDropTextDelay 2>/dev/null || echo unset) $(defaults read com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile 2>/dev/null || echo unset)"; }
fresh unset unset; defaults -currentHost delete com.apple.coreservices.useractivityd ClipboardSharingEnabled 2>/dev/null; defaults delete NSGlobalDomain NSDragAndDropTextDelay 2>/dev/null; defaults write com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile -bool true
on files.noUniversalClipboard system.noTextClippings apps.textEditBlank
for end in force quit; do try "Universal Clipboard, text clippings and TextEdit, $end"; had "as they were" eq "$(three)" "unset unset 1"; start; closewin; had "Perch changed all three" eq "$(three)" "0 -1 0"; $end; did "Perch is gone" not alive; saw "all three are as they were" upto 10 "unset unset 1" three; done
off files.noUniversalClipboard system.noTextClippings apps.textEditBlank; fresh unset unset

section "T6 opened again while the helper is putting things back"
helper() { pgrep -f "^/bin/sh $SUP/tweaks-restore.sh" >/dev/null; }
allof() { echo "$(two) $(flag) | $(three) | $(kept)"; }
try "opened while the helper is at work"; fresh unset unset; on files.noUniversalClipboard system.noTextClippings apps.textEditBlank; had "as they were" eq "$(three)" "unset unset 1"; start; turnoff; closewin; had "all of it is off" eq "$(allof)" "0/0 1 | 0 -1 0 | defaults-restore.json tweaks-restore.sh "
perl -pi -e 's/^now=/sleep 0.6; now=/' "$SUP/tweaks-restore.sh"; had "its helper takes three seconds in this try" grep -q '^sleep 0.6; now=' "$SUP/tweaks-restore.sh"; kill -9 "$(pid)"; for i in $(seq 1 80); do helper && break; sleep 0.05; done; had "the helper is at work" helper; had "Perch is gone" not alive
open -a /Applications/Perch.app; BOTH=0; for i in $(seq 1 60); do alive && helper && BOTH=$((BOTH+1)); sleep 0.05; done; echo "  both were there $BOTH times of 60"; did "both ran at the same time" test $BOTH -gt 3; sleep 6; closewin
saw "all of it stays off" eq "$(allof)" "0/0 1 | 0 -1 0 | defaults-restore.json tweaks-restore.sh "; force; saw "the tiling is as it was after the next sudden end" upto 12 unset/unset two; saw "the others too" upto 6 "unset unset 1" three; sleep 0.5; saw "nothing is left in the folder of Perch" eq "$(ls "$SUP" | grep -c restore)" 0
off files.noUniversalClipboard system.noTextClippings apps.textEditBlank
fresh unset unset; start; turnoff; closewin
for d in 0.3 0.6 0.9 1.2 1.5 1.8; do try "opened again $d s after a sudden end"; had "it is off" eq "$(two) $(flag)" "0/0 1"; P1=$(pid); kill -9 "$P1"; sleep $d; start; did "another Perch runs" not eq "$(pid)" "$P1"; alive || void "none runs"; sleep 2.5; saw "it stays off, and its helper has its lines" eq "$(two) $(flag) $(kept)" "0/0 1 defaults-restore.json tweaks-restore.sh "; done
quit; saw "as it was after the last one quit" upto 4 unset/unset two

section "T7 a second copy of Perch that is closed again"
try "the second copy quits"; fresh unset unset; start; turnoff; closewin; had "it is off" eq "$(two) $(flag)" "0/0 1"; P1=$(pid); open -n -a /Applications/Perch.app; sleep 6; had "two run" eq "$(copies)" 2; P2=$(pgrep -x Perch | grep -vx "$P1" | head -1); "$T/probe" --quit "$P2"
SEEN=""; for i in $(seq 1 40); do SEEN="$SEEN $(two)"; kill -0 "$P2" 2>/dev/null || break; sleep 0.1; done; echo "  while it quit: $(echo $SEEN | tr ' ' '\n' | uniq -c | tr -s ' \n' ' ')"; did "the second is gone" not kill -0 "$P2"; did "the first runs" kill -0 "$P1"; sleep 6
saw "it is off again under the first" eq "$(two) $(flag)" "0/0 1"; sleep 5; saw "and stays so" eq "$(two) $(flag)" "0/0 1"; quit; saw "as it was after the first quit" upto 4 unset/unset two; fresh unset unset
