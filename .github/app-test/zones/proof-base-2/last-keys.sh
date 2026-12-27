ALL="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.doubleTap keys.shiftGuard keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
only() { local k; for k in $ALL; do defaults write $D $k -bool false; done; for k in "$@"; do defaults write $D $k -bool true; done; }
on() { hand taps Perch | grep -c " on "; }
AREA="0 25 1920 976"; T=WinA; W="Alpha one"
only; quit || force; start >/dev/null; closewin; theresA; back
section "copy, cut and paste: another app first, then the search field of Settings"
# held WORD LABEL : the clipboard holds "before"; ⌘A and ⌘C put WORD there
held() { printf before | pbcopy; hand edit a c > /tmp/e; cat /tmp/e; [ "$(pbpaste)" = "$1" ] && pass "$2: ⌘A and ⌘C copy" || fail "$2: the clipboard holds [$(pbpaste | head -c 40)]"; }
back; hand type a b c; sleep 0.3; hand focus WinA; printf before | pbcopy; hand edit a c; [ "$(pbpaste)" != before ] && pass "WinA: ⌘A and ⌘C copy" || fail "WinA: nothing was copied, so this test cannot tell"
settings General >/dev/null
try() { puppet key cmd+f; sleep 0.4; puppet type "$1"; sleep "$2"; hand focus $D; held "$1" "$1 after $2 s"; hand focus $D; printf before | pbcopy; hand edit x; hand focus $D; hand edit v; hand focus $D; }
try clock 0.5; try tab 4; try ring 0.1
note "with the other sender of keys, looked at every tenth of a second"; puppet key cmd+f; sleep 0.4; puppet type wheel; sleep 0.5; printf before | pbcopy; puppet key cmd+a; sleep 0.3; hand focus $D; puppet key cmd+c; for i in $(seq 1 40); do [ "$(pbpaste)" = wheel ] && break; sleep 0.1; done; echo "look $i: [$(pbpaste)]"; hand focus $D; shot search-copy
puppet key cmd+a delete; closewin
note "the same in the launcher"; defaults write $D launcher.enabled -bool true; quit; start >/dev/null; closewin; back; puppet key alt+space; sleep 1; puppet type seven; sleep 0.8; held seven "the launcher"; shot launcher-copy; puppet key esc esc; defaults write $D launcher.enabled -bool false
section "Command W and M in What's New"
sett() { puppet windows Perch | grep -c '"Perch Settings" layer 0'; }; news() { puppet windows Perch | grep -c "What's New in Perch\" layer 0"; }
settings General >/dev/null; puppet axpress "What's New" --exact --role AXButton >/dev/null; sleep 1.5; echo "Settings $(sett), What's New $(news)"; hand front; puppet key cmd+w; sleep 0.8; [ "$(news)" = 0 ] && [ "$(sett)" = 1 ] && pass "⌘W closes What's New and leaves Settings" || fail "Settings $(sett), What's New $(news)"; closewin
section "thirty seconds in a password field, with every key feature on"
only windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled
quit || force; start >/dev/null; closewin; back; B=$(on); wopen WinP "Secret:1100,207,600,400;secret"; hand raise WinP Secret; hand front; hand state | grep -o "secure.*"
holder() { ioreg -l -w 0 | grep -o 'SecureInputPID"=[0-9]*' | sort -u | tr '\n' ' '; echo "WinP is $(pgrep -x WinP), Perch is $(pid)"; }
holder; P0=$(fr WinP Secret); n=$(keysin WinP); for i in 1 2 3 4 5 6; do hand type a b; sleep 4.5; done; echo "$(( $(keysin WinP) - n )) of 12 keys arrived in the field"; [ "$(on)" = "$B" ] && pass "all $B taps are still on" || fail "$(on) of $B taps"; hand ring left; [ "$(fr WinP Secret)" = "$P0" ] && pass "the ring stands still there" || fail "the window went to $(fr WinP Secret)"
note "a click takes the keyboard to another window"; hand set WinA "Alpha one" $W0 >/dev/null; puppet click 420 420; sleep 1; hand front; hand state | grep -o "secure.*"; holder; hand ring left; F1=$(fr WinA "Alpha one"); echo "the ring there: $F1"; if hand state | grep -q "secure false"; then same "the ring after a click into another window" "$(wantf left "$AREA")" "$F1"; else echo "WinP keeps the keyboard secret in the background, so macOS hides the arrow from every app"; [ "$F1" = "$W0" ] && pass "and the window stands still" || fail "and the window went to $F1"; fi
wquit WinP; back; hand state | grep -o "secure.*"; hand ring left; same "the ring once that window is gone" "$(wantf left "$AREA")" "$(fr WinA "Alpha one")"; words WinA "after the password field"; clicks WinA "after the password field"; back; only
