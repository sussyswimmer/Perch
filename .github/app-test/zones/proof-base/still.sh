ALL="windows.maximize windows.yellowHides windows.modifierDrag windows.unminimize windows.quitOnClose snippets.enabled keys.quitHold keys.closeHold keys.debounce mouse.invert mouse.clickFilter finder.cut finder.returnOpens finder.escUp finder.middleClick dictation.enabled swoop.enabled"
only() { local k; for k in $ALL; do defaults write $D $k -bool false; done; for k in "$@"; do defaults write $D $k -bool true; done; }
on() { hand taps Perch | grep -c " on "; }
section "every key feature on: fast typing"
only $ALL; quit || force; start >/dev/null; closewin; hand raise WinA "Alpha one"; hand taps Perch | cut -c1-100; TAPS=$(on); echo "$TAPS taps are on"
soak() { local n; hand raise WinA "Alpha one"; n=$(keysin WinA); hand soak $1 /tmp/sent.txt; sleep 1; grep " KEY " "$OUT/WinA-keys.log" | tail -n "+$((n+1))" | cut -d' ' -f3 > /tmp/got.txt; echo "sent $(wc -w < /tmp/sent.txt) arrived $(wc -w < /tmp/got.txt)"; diff <(cat /tmp/sent.txt; echo) /tmp/got.txt > /tmp/soak.diff && pass "$2: every letter arrived, in order" || { fail "$2: letters are lost or swapped"; head -12 /tmp/soak.diff; }; }
soak 60 "a minute of fast typing"; soak 60 "a second minute"; feel; cpu
section "Perch stands still for 25 s"
Q=$(pid); kill -STOP $Q; S0=$(date +%s); hand raise WinA "Alpha one"; n=$(keysin WinA); hand type a b c d; for i in 1 2 3 4 5 6 7 8; do sleep 0.5; [ $(( $(keysin WinA) - n )) -ge 4 ] && break; done; echo "4 keys: $(( $(keysin WinA) - n )) arrived after $(( $(date +%s) - S0 )) s"; hand arrive key 10; hand arrive move 10; while [ $(( $(date +%s) - S0 )) -lt 25 ]; do sleep 1; done; hand arrive key 10; echo "taps on while it stands: $(on)"
kill -CONT $Q; for i in $(seq 1 20); do sleep 1; [ "$(on)" = "$TAPS" ] && break; done; [ "$(on)" = "$TAPS" ] && pass "all $TAPS taps are on again after $i s" || fail "$(on) of $TAPS taps on after $i s"
words WinA "after standing still"; clicks WinA "after standing still"; back; hand ring left; same "the ring after standing still" "$(wantf left "$AREA")" "$(fr $T "$W")"; hand ring z; wopen WinB "Beta one:200,300,520,360"; hand raise WinA "Alpha one"; hand cmdtab tab | tail -2; hand raise WinA "Alpha one"; hand cmdtab tab | grep -q RIGHT && pass "the switcher after standing still" || fail "the switcher after standing still"; hand state
only; quit || force
