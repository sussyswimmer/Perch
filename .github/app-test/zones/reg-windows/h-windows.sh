# Minimize All and Unminimize All, and Command-Tab to a window on another desktop
section "H1 Minimize All and Unminimize All"
wquit WinA WinB WinC WinM; wopen WinA "Marble:100,100,700,500" "Opal:160,180,640,420"; wopen WinB "Beta:900,200,520,360"; wopen WinC "Gamma:1000,500,500,400"
all() { echo "$(st WinA)$(st WinB)$(st WinC)"; }
frames() { echo "$(fr WinA Marble), $(fr WinA Opal), $(fr WinB Beta), $(fr WinC Gamma)"; }
rm -f "$OUT/fired.txt"
try "Minimize All"; hand raise WinC Gamma >/dev/null; had "none of the four is in the Dock" eq "$(all)" 0000; had "a key reaches Perch" heard; F=$(frames); shot min-before; hand hot 40; until_ 1111 all >/dev/null; sleep 0.8; did "a key still reaches Perch" heard; shot min-after
saw "all four are in the Dock" eq "$(all)" 1111; saw "none of them is on the screen" not has "$(hand list)" ' Win[A-C] '
try "Unminimize All"; had "all four are in the Dock" eq "$(all)" 1111; had "a key reaches Perch" heard; hand hot 45; until_ 0000 all >/dev/null; sleep 1.2; did "a key still reaches Perch" heard; shot unmin-after
saw "none is in the Dock" eq "$(all)" 0000; saw "all four are where they were" eq "$(frames)" "$F"; saw "all four are on the screen" eq "$(hand list | grep -cE ' Win[A-C] "(Marble|Opal|Beta|Gamma)"')" 4
section "H2 Command-Tab to another desktop"
wquit WinA WinB WinC
now() { hand spaces | tail -1 | sed 's/.* now //'; }
desks() { hand spaces | tail -1 | sed 's/ now .*//' | grep -oE ' [0-9]+' | wc -l | tr -d ' '; }
desk() { hand space left; hand space left; hand space left; [ "$1" = 2 ] && hand space right; sleep 0.4; }
wopen WinA "Marble:100,100,700,500"; wopen WinB "Beta:200,300,520,360"; echo "desktops at first: $(hand spaces | tail -1)"
# one more desktop: by the name of the button in Mission Control, or by where it stands
if [ "$(desks)" -lt 2 ]; then open -a "Mission Control"; sleep 2; puppet move 960 5; sleep 1.2; shot mission; AXAPP=com.apple.dock puppet axpress "add desktop"; sleep 1
  for p in "1885 50" "1890 70" "1875 90"; do [ "$(desks)" -ge 2 ] && break; puppet click $p; sleep 1; done; puppet key esc; sleep 1.2; rest; fi
had_two() { eq "$([ "$(desks)" -ge 2 ] && echo two)" two; }
desk 1; ONE=$(now); hand space right; TWO=$(now); wopen WinC "Gamma:1000,300,500,400"; echo "desktops $ONE and $TWO: $(where)"
# to APP TITLE letters... : the switcher with these letters, then where that leads
to() { local a="$1" t="$2" R; shift 2; echo "    before: $(where)"; R=$(hand cmdtab tab "$@"); echo "$R" | grep -E 'marked|card' | tail -2 | sed 's/^/    /'; saw "the card of $t is there and was chosen" has "$R" "marked .*$t"; soonat "$a" "$t" >/dev/null; sleep 0.6; saw "$a $t is in front, with the keys" at "$a" "$t"; echo "    after: $(where)"; shot "desk-$TRIES"; }
for r in 1 2; do time_left "Command-Tab to another desktop, round $r" || break
  try "from desktop 2 to a window on desktop 1 ($r)"; desk 2; hand raise WinC Gamma >/dev/null; had "there are two desktops" had_two; had "Gamma is in front" at WinC Gamma; had "this is desktop 2" eq "$(now)" "$TWO"; had "it is not desktop 1" not eq "$(now)" "$ONE"; to WinA Marble m a r b; saw "this is desktop 1" eq "$(now)" "$ONE"; saw "what is typed goes there" typed WinA
  try "from desktop 1 to a window on desktop 2 ($r)"; desk 1; hand raise WinA Marble >/dev/null; had "there are two desktops" had_two; had "Marble is in front" at WinA Marble; had "this is desktop 1" eq "$(now)" "$ONE"; to WinC Gamma g a m m; saw "this is desktop 2" eq "$(now)" "$TWO"; saw "what is typed goes there" typed WinC
done
desk 1
