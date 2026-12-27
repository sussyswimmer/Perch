section "Command Q and Command W, twice, on other keyboards"
only4() { local k; for k in keys.doubleTap keys.shiftGuard keys.quitHold keys.closeHold; do defaults write $D $k -bool false; done; for k in "$@"; do defaults write $D $k -bool true; done; quit || force; start >/dev/null; closewin; }
fresh_() { running WinQ || { wopen WinQ "Quebec one:400,300,600,400" "Quebec two:500,360,600,400"; }; hand raise WinQ "${1:-Quebec one}" >/dev/null; }
once() { # layout code what the app should see: the press arrives at once
  local n got; n=$(keysin WinQ); hand chord cmd "#$2"; sleep 0.8; got=$(newkeys WinQ $n); [[ "$got" == "KEY $2 "* ]] && running WinQ && pass "$1: $3 arrives with the first press" || fail "$1: $3: the app saw [$got], $(running WinQ && echo runs || echo gone)"; }
waits() { # layout code extra... : nothing happens yet
  local l="$1" c="$2"; shift 2; hand chord cmd "#$c" "$@"; sleep 0.9; running WinQ && pass "$l: ⌘Q as key $c, $*: the app stays" || fail "$l: ⌘Q as key $c, $*: the app is gone"; }
goes() { local l="$1" m="$2" c="$3"; shift 3; hand chord $m "#$c" "$@"; sleep 1; running WinQ && fail "$l: $m key $c $*: the app is still there" || pass "$l: $m key $c $*: the app quits"; }
wstays() { hand chord cmd "#$2" ${3:-}; sleep 0.8; hand list | grep -q "Quebec two" && pass "$1: one ⌘W (key $2 ${3:-}): the window stays" || fail "$1: one ⌘W (key $2 ${3:-}): the window is gone"; }
wgoes() { local l="$1" c="$2"; shift 2; hand chord cmd "#$c" "$@"; sleep 1; hand list | grep -q "Quebec two" && fail "$l: ⌘W key $c $*: the window is still there" || pass "$l: ⌘W key $c $*: the window closes"; }
only4 keys.doubleTap
lay_ French; fresh_; once French 12 "⌘A"; once French 13 "⌘Z"; fresh_ "Quebec two"; wstays French 6; wgoes French 6 times:2 gap:0.2; waits French 0 hold:0.05; shot quit-once; goes French cmd 0 times:2 gap:0.2
lay_ US; fresh_; once US 0 "⌘A"; waits US 12 hold:0.05; fresh_ "Quebec two"; wstays US 13; wgoes US 13 times:2 gap:0.2; goes US cmd 12 times:2 gap:0.2
lay_ Dvorak; fresh_; once Dvorak 12 "⌘'"; waits Dvorak 7 hold:0.05; goes Dvorak cmd 7 times:2 gap:0.2
lay_ Russian; fresh_; waits Russian 12 hold:0.05; goes Russian cmd 12 times:2 gap:0.2
section "Command Q and Command W, held, on a French keyboard"
lay_ French; only4 keys.quitHold keys.closeHold; fresh_; once French 12 "⌘A"; once French 13 "⌘Z"; fresh_ "Quebec two"; wstays French 6 hold:0.2; wgoes French 6 hold:1.4; waits French 0 hold:0.2; goes French cmd 0 hold:1.4
section "Command Q with Shift, on a French keyboard"
only4 keys.shiftGuard; fresh_; once French 12 "⌘A"; waits French 0 hold:0.05; goes French cmd+shift 0
lay_ US; only4; wquit WinQ; hand state
