W0="303 207 701 503"; T=WinA; W="Alpha one"; AREA="0 25 1920 976"
only() { local k; for k in $ALL; do defaults write $D $k -bool false; done; for k in "$@"; do defaults write $D $k -bool true; done; }
ALL="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.doubleTap keys.shiftGuard keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
on() { hand taps Perch | grep -c " on "; }
which_() { hand taps Perch | sed -E 's/.*(on|off) events ([0-9a-f]+).*/\2 \1/' | sort | tr '\n' ',' ; }
wopen WinA "Alpha one:300,200,700,500"; back; hand list
section "Perch stands still for 25 s, twice"
only windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled
quit || force; start >/dev/null; closewin; back; TAPS=$(on); echo "$TAPS taps: $(which_)"
for r in 1 2; do Q=$(pid); kill -STOP $Q; S0=$(date +%s); hand type a b c d; hand arrive move 10; hand arrive key 6; while [ $(( $(date +%s) - S0 )) -lt 25 ]; do sleep 1; done; echo "round $r, while it stands: $(which_)"
kill -CONT $Q; sleep 3; echo "3 s after, nothing touched: $(which_)"; puppet move 900 600; puppet move 960 620; hand type a; for i in $(seq 1 20); do [ "$(on)" = "$TAPS" ] && break; sleep 1; done; [ "$(on)" = "$TAPS" ] && pass "round $r: all $TAPS taps are on $i s after the pointer moved" || fail "round $r: $(which_)"
words WinA "after standing still"; clicks WinA "after standing still"; back; hand ring left; same "the ring" "$(wantf left "$AREA")" "$(fr $T "$W")"; done
only; quit || force; start >/dev/null; closewin
section "from a password field back to other windows"
wopen WinP "Secret:303,207,701,503;secret"; hand set WinP Secret $W0; hand raise WinP Secret; P0=$(fr WinP Secret); hand state | grep -o "secure.*"; hand ring left; [ "$(fr WinP Secret)" = "$P0" ] && pass "in the password field the ring stands still" || fail "the window went to $(fr WinP Secret)"
back; for i in $(seq 1 12); do hand state | grep -q "secure false" && break; sleep 0.25; done; echo "secure input ends after $i looks: $(hand state | grep -o 'secure.*')"; hand ring left; same "the ring in the next window" "$(wantf left "$AREA")" "$(fr $T "$W")"; puppet move 1500 900; wquit WinP; back; hand ring left; same "the ring once the password field is gone" "$(wantf left "$AREA")" "$(fr $T "$W")"; back
section "signs on two more keyboards"
for l in "Italian-Pro 33 [" "Swedish-Pro 19 @"; do set -- $l; hand input com.apple.keylayout.$1; sleep 0.4; for s in 0.08 0.4; do back; n=$(keysin WinA); hand opt $s "#$2"; got=$(newkeys WinA $n); [ "$got" = "KEY $2 \"$3\" " ] && [ "$(fr $T "$W")" = "$W0" ] && pass "$1: $3 after $s s" || fail "$1: $3 after $s s: typed [$got] window $(fr $T "$W")"; done; done; hand input com.apple.keylayout.US
section "W in the switcher on TextEdit"
defaults write com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile -bool false; echo "kept" > /tmp/kept.txt; open -a TextEdit; sleep 3; puppet key cmd+n; sleep 1.5; hand list | grep TextEdit; puppet type "not saved"; sleep 1; back; hand cmdtab tab cards w sleep:1.5 cards shot:te-asks esc > /tmp/c6; cat /tmp/c6; sleep 0.5; hand list | grep TextEdit; awk '/marked/{b++} b==1 && /  card /' /tmp/c6 | grep -q TextEdit && hand list | grep -q 'TextEdit "Untitled' && pass "text not saved: the card stays, the window too" || fail "text not saved: see the picture"; shot te-after
open -a TextEdit; sleep 1; puppet key esc; sleep 0.5; pkill -x TextEdit; sleep 1; open -a TextEdit /tmp/kept.txt; sleep 2.5; hand list | grep TextEdit; back; hand cmdtab tab w sleep:1.2 cards esc > /tmp/c7; cat /tmp/c7; grep "  card " /tmp/c7 | grep -q "kept.txt" && fail "a saved text keeps its card" || pass "a saved text: its card goes"; hand list | grep -q "kept.txt" && fail "and is still open" || pass "and it is closed"; pkill -x TextEdit
section "copy, cut and paste in the search field of Settings"
settings General; for w in clock tab ring; do puppet key cmd+f; sleep 0.4; puppet key cmd+a; sleep 0.2; puppet type "$w"; sleep 0.5; printf before | pbcopy; puppet key cmd+a; sleep 0.3; puppet key cmd+c; sleep 0.4; [ "$(pbpaste)" = "$w" ] && pass "⌘A, ⌘C: $w" || fail "⌘C: [$(pbpaste)] should be $w"; printf before | pbcopy; puppet key cmd+x; sleep 0.4; [ "$(pbpaste)" = "$w" ] && pass "⌘X" || fail "⌘X: [$(pbpaste)]"; puppet key cmd+v; sleep 0.4; echo "  the field after ⌘V: $(puppet ax $D 12 | grep -m1 AXSearchField | grep -o 'value="[^"]*"')"; done
printf before | pbcopy; puppet key cmd+f cmd+a cmd+c; sleep 0.4; echo "in one go: [$(pbpaste)]"; shot search; puppet key cmd+a delete
section "Command Q in Perch's own window with the keys that guard it"
own() { local k; for k in keys.doubleTap keys.quitHold keys.shiftGuard; do defaults write $D $k -bool false; done; defaults write $D $1 -bool true; quit || force; start >/dev/null; settings General >/dev/null; hand front; }
goes() { sleep 2; alive && fail "$1: Perch runs on" || pass "$1: Perch quits"; }
own keys.doubleTap; puppet key cmd+q; sleep 0.4; shot quit-twice; sleep 0.8; alive && pass "twice: one ⌘Q and Perch stays" || fail "twice: one ⌘Q quits Perch"; hand chord cmd "#12" times:2 gap:0.2; goes "twice"
own keys.quitHold; puppet key cmd+q; sleep 1; alive && pass "held: a short ⌘Q and Perch stays" || fail "held: a short ⌘Q quits Perch"; hand chord cmd "#12" hold:1.4; goes "held"
own keys.shiftGuard; puppet key cmd+q; sleep 1; alive && pass "with Shift: ⌘Q and Perch stays" || fail "with Shift: ⌘Q quits Perch"; hand chord cmd+shift "#12"; goes "with Shift"
only
section "new keys are recorded with Command Q, W, H and M"
start >/dev/null; settings Panel; rec() { puppet clickon "Shortcut " --role AXButton >/dev/null || echo "no field"; sleep 0.5; puppet key $1; sleep 0.8; echo "  $1: $(puppet find "Shortcut " --role AXButton | grep -o 'desc="[^"]*"' | head -1), Settings $(puppet windows Perch | grep -c '"Perch Settings" layer 0')"; alive && puppet windows Perch | grep -q '"Perch Settings" layer 0' && puppet find "Shortcut $2" >/dev/null && pass "the field takes $2" || fail "$1 in the field: Perch $(pid)"; }
rec cmd+w "⌘W"; rec cmd+h "⌘H"; rec cmd+m "⌘M"; rec cmd+q "⌘Q"; shot recorded; rec ctrl+opt+n "⌃⌥N"; closewin
