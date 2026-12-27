section "the switcher on a French keyboard"
cards_() { grep -c "  card " "$1"; }
wopen WinB "Beta one:200,300,520,360" "Beta zed:900,120,560,380"; wopen WinC "Gamma one:1000,300,500,400"
front3() { hand raise WinC "Gamma one"; hand raise WinB "Beta one"; hand raise WinA "Alpha one"; }
lay_ French; front3; hand cmdtab tab cards esc > /tmp/c0; ALLC=$(cards_ /tmp/c0); echo "$ALLC cards: $(grep '  card ' /tmp/c0 | cut -d' ' -f4-7 | tr '\n' ';')"
front3; hand cmdtab tab key:12 cards shot:sw-french-a esc > /tmp/c1; cat /tmp/c1; sleep 0.5; running WinB && running WinA && pass "the key that types a: nothing quits, $(cards_ /tmp/c1) of $ALLC cards left" || fail "the key that types a quit an app"
front3; hand cmdtab tab key:13 cards esc > /tmp/c2; cat /tmp/c2; sleep 0.5; [ "$(hand list | grep -c 'WinB')" = 2 ] && grep "  card " /tmp/c2 | grep -q "Beta zed" && [ "$(cards_ /tmp/c2)" -lt "$ALLC" ] && pass "the key that types z looks for z and closes nothing" || fail "the key that types z: $(hand list | grep WinB | tr '\n' ';')"
front3; hand cmdtab tab key:6 sleep:0.8 cards esc > /tmp/c3; cat /tmp/c3; hand list | grep -q "Beta one" && fail "the key that types w: Beta one is still open" || pass "the key that types w closes the marked window"; grep "  card " /tmp/c3 | grep -q "Beta one" && fail "its card stays" || pass "its card goes"; hand list | grep -q "Beta zed" && pass "the other window stays" || fail "the other window is gone too"
hand raise WinC "Gamma one"; hand raise WinB "Beta zed"; hand raise WinA "Alpha one"; hand cmdtab tab key:0 sleep:0.8 cards esc | tail -6; running WinB && fail "the key that types q: WinB still runs" || pass "the key that types q quits the marked app"; running WinC && running WinA && pass "and no other" || fail "another app went too"
lay_ US
section "Q and W held too long in the switcher"
wquit WinB WinC; for a in WinB WinC WinE; do wopen $a "$a one:300,300,600,400"; done; hand raise WinA "Alpha one"
hand cmdtab tab long:12,1.2 esc | tail -2; sleep 1.2; L=0; for a in WinB WinC WinE; do running $a && L=$((L+1)); done; [ $L = 2 ] && running WinA && pass "Q held for 1.2 s quits one app" || fail "Q held for 1.2 s: $L of 3 left"
wopen WinD "One:200,200,500,300" "Two:240,240,500,300" "Three:280,280,500,300" "Four:320,320,500,300" "Five:360,360,500,300"; hand raise WinA "Alpha one"; hand cmdtab tab long:13,1.2 esc | tail -2; sleep 1; L=$(hand list | grep -c "WinD"); [ $L = 4 ] && pass "W held for 1.2 s closes one window" || fail "W held for 1.2 s: $L of 5 left"; wquit WinD
section "W on a window that asks first"
wopen WinK "Keeps:500,250,600,400;asks" "Plain:700,350,500,300"; hand raise WinK Keeps; hand raise WinA "Alpha one"
hand cmdtab tab w sleep:1.2 cards shot:sw-asks esc > /tmp/c4; cat /tmp/c4; grep ASKED "$OUT/WinK-keys.log" | tail -1; hand list | grep -q "Keeps" || fail "the window is gone without an answer"; grep "  card " /tmp/c4 | grep -q "Keeps" && pass "a window that asks keeps its card" || fail "a window that asks lost its card"
AXAPP=WinK puppet clickon "Throw Away" >/dev/null || echo "no question to answer"; sleep 0.8; hand raise WinK Plain; hand raise WinA "Alpha one"; hand cmdtab tab w sleep:1.0 cards esc > /tmp/c5; grep "  card " /tmp/c5 | grep -q "Plain" && fail "a closed window keeps its card" || pass "a window that closes loses its card"; hand list | grep -q Plain && fail "Plain is still open" || pass "and is closed"
echo "- TextEdit, with something written and not saved"; osascript -e 'tell application "TextEdit" to make new document with properties {text:"not saved"}' >/dev/null; open -a TextEdit; sleep 1; hand list | grep TextEdit; hand raise WinA "Alpha one"; hand cmdtab tab w sleep:1.5 cards shot:sw-textedit esc > /tmp/c6; cat /tmp/c6; grep "  card " /tmp/c6 | grep -q "TextEdit" && pass "TextEdit: the card stays while it asks" || fail "TextEdit: the card is gone"; hand list | grep TextEdit; pkill -x TextEdit
wquit WinK WinB WinC WinE; hand state
