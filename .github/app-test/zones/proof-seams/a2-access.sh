# Accessibility off and on: of another app, then of Perch
section "Accessibility of another app off and on again"
row_ test.WinB; open_switch; [ "$(DB test.WinB)" = 2 ] || { press_ WinB on; stored test.WinB 2; }; [ "$(DB $D)" = 2 ] || { press_ Perch on; stored $D 2; }
raise WinA; sleep 7; B=$(hits); echo "    $B taps on: $(seam taps)"
S="after Accessibility of another app went off and on"; try "$S"; had "it is on" eq "$(DB test.WinB)" 2; T2=$(now); press_ WinB off; did "macOS stored that it is off" stored test.WinB 0; sleep 1.5; press_ WinB on; did "and that it is on" stored test.WinB 2; sleep 9; did "Perch made its taps anew" least 3 "$(made "$T2")"; saw "all $B are on" eq "$(hits)" "$B"; GO=$OK; settled
echo "    made anew: $(made "$T2"), $(seam taps)"; [ $GO = 1 ] && { tab_ "$S"; q_ "$S"; ql_ "$S" talk; left_ "$S"; hold_ "$S"; }
section "Accessibility of Perch off and on again"
S="after Accessibility of Perch went off and on"; P0=$(pid); paneset; try "$S"; had "it is on" eq "$(DB $D)" 2; T2=$(now); press_ Perch off; did "macOS stored that it is off" stored $D 0; sleep 2.5; saw "no tap is left" eq "$(hits)" 0; press_ Perch on; did "and that it is on" stored $D 2; saw "all $B are on again" back_ "$B"; did "it is the same Perch" eq "$(pid)" "$P0"; sleep 5; GO=$OK; settled
echo "    $(seam taps)"; [ $GO = 1 ] && { tab_ "$S"; tab_ "$S" talk; q_ "$S"; ql_ "$S"; left_ "$S"; hold_ "$S"; }

section "hands-free, then Accessibility off for Perch"
quick_off() { local off; off=$(micoff "$(micon "$T1")"); echo "off $([ -n "$off" ] && calc "$off-$AT" || echo NEVER) s after the switch"; [ -n "$off" ] && [ "$(python3 -c "print(1 if -0.05<=$off-$AT<=1.2 else 0)")" = 1 ]; }
paneset; for r in 1 2 3; do try "hands-free, then Accessibility off ($r)"; raise WinA; had "WinA is in front and nothing listens" idle WinA; had "all taps are on" eq "$(hits)" "$B"; b="$(words_)"; T1=$(now); seam seq +54 w0.12 -54 > "$W/seq.txt"; UP=$(awk '$1=="up" && $2==54 {print $3}' "$W/seq.txt"); sleep "$(calc "1+0.7*$r")"; had "the microphone is on, without the key" eq "$(live)" on
  [ $r = 1 ] && shot hands-free; press_ Perch off; did "macOS stored that it is off" stored $D 0; sleep 6; echo "    $(quick_off)"; saw "the microphone went off at once" quick_off; saw "and is off" off_; saw "nothing was typed" eq "$(words_)" "$b"; [ $r = 1 ] && shot hands-free-after
  press_ Perch on; stored $D 2; back_ "$B" || { quit; start; shut; }; sleep 5; calm; done
