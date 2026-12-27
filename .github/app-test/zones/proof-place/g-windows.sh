# All windows into the Dock and back, and Command-Tab to a window on another desktop and in full screen.
section "G1 Minimize All and Unminimize All"
st() { hand mins "$1" | grep -oE '=[01]' | tr -d '=\n'; }
wquit WinA WinB WinC WinM; wopen WinA "Marble:100,100,700,500" "Opal:160,180,640,420"; wopen WinB "Beta:900,200,520,360"; wopen WinC "Gamma:1000,500,500,400"
all() { echo "$(st WinA)$(st WinB)$(st WinC)"; }
frames() { echo "$(fr WinA Marble), $(fr WinA Opal), $(fr WinB Beta), $(fr WinC Gamma)"; }
list() { echo "    $1: $(hand list | grep -E ' Win[A-C] ' | sed -E 's/^[0-9]+ //' | tr '\n' ';')"; }
rm -f "$OUT/fired.txt"
for r in 1 2; do
  try "Minimize All ($r)"; hand raise WinC Gamma; had "none of the four is in the Dock" eq "$(all)" 0000; had "a key reaches Perch" heard; F=$(frames); list "on the screen before"; echo "    in the Dock before: $(hand mins WinA) $(hand mins WinB) $(hand mins WinC)"; shot "min-$r-before"; hand hot 40; until_ 1111 all >/dev/null; sleep 0.8; did "a key still reaches Perch" heard
  list "on the screen after"; echo "    in the Dock after: $(hand mins WinA) $(hand mins WinB) $(hand mins WinC)"; shot "min-$r-after"; saw "all four are in the Dock" eq "$(all)" 1111; saw "none of them is on the screen" not has "$(hand list)" ' Win[A-C] '
  try "Unminimize All ($r)"; had "all four are in the Dock" eq "$(all)" 1111; had "a key reaches Perch" heard; hand hot 45; until_ 0000 all >/dev/null; sleep 1.2; did "a key still reaches Perch" heard; list "on the screen after"; echo "    in the Dock after: $(hand mins WinA) $(hand mins WinB) $(hand mins WinC)"; shot "unmin-$r-after"
  saw "none is in the Dock" eq "$(all)" 0000; saw "all four are where they were" eq "$(frames)" "$F"; saw "all four are on the screen" eq "$(hand list | grep -cE ' Win[A-C] "(Marble|Opal|Beta|Gamma)"')" 4; for a in WinA WinB WinC; do [ "$(st $a | tr -d 0)" ] && { pkill -x $a; sleep 0.4; [ $a = WinA ] && wopen WinA "Marble:100,100,700,500" "Opal:160,180,640,420"; [ $a = WinB ] && wopen WinB "Beta:900,200,520,360"; [ $a = WinC ] && wopen WinC "Gamma:1000,500,500,400"; }; done
done
section "G2 Command-Tab to another desktop"
wquit WinA WinB WinC
where() { echo "$(hand spaces | tail -1), $(hand front)"; }
at() { local f a t i j r; f=$(hand front); echo "$(where)"; IFS='|' read -r a t i j r <<< "$f"; [ "$a" = "$1" ] && [ "$t" = "$2" ] && [ "$i" = "$j" ]; }
now() { hand spaces | tail -1 | sed 's/.* now //'; }
desks() { hand spaces | tail -1 | sed 's/ now .*//' | grep -oE ' [0-9]+' | wc -l | tr -d ' '; }
desk() { hand space left; hand space left; hand space left; [ "$1" = 2 ] && hand space right; sleep 0.4; }
wopen WinA "Marble:100,100,700,500"; wopen WinB "Beta:200,300,520,360"; echo "desktops at first: $(hand spaces | tail -1)"
# one more desktop: by the name of the button in Mission Control, or by where it stands
if [ "$(desks)" -lt 2 ]; then open -a "Mission Control"; sleep 2; puppet move 960 5; sleep 1.2; shot mission; AXAPP=com.apple.dock puppet axpress "add desktop"; sleep 1
  for p in "1885 50" "1890 70" "1875 90"; do [ "$(desks)" -ge 2 ] && break; AXAPP=com.apple.dock puppet find "desktop" | head -4; puppet click $p; sleep 1; done; puppet key esc; sleep 1.2; rest; fi
had_two() { eq "$([ "$(desks)" -ge 2 ] && echo two)" two; }
desk 1; ONE=$(now); hand space right; TWO=$(now); wopen WinC "Gamma:1000,300,500,400"; echo "desktops $ONE and $TWO: $(hand spaces | tail -1), $(where)"
# to APP TITLE letters... : the switcher with these letters, then where that leads. Lists and pictures before and after.
to() { local a="$1" t="$2" R i; shift 2; echo "    before: $(where); all windows: $(hand list all | grep -E 'Win[A-C] |TextEdit ' | grep -v '""' | cut -d' ' -f1-3 | tr '\n' ';')"; shot "tab-$TRIES-before"; R=$(hand cmdtab tab "$@"); echo "$R" | grep -E 'marked|card' | tail -2 | sed 's/^/    /'; did "the card of $t was chosen" has "$R" "marked .*$t"
  for i in 1 2 3 4 5 6 7 8; do at "$a" "$t" >/dev/null && break; sleep 0.4; done; sleep 0.6; shot "tab-$TRIES-after"; saw "$a $t is in front, with the keys" at "$a" "$t"; echo "    after: $(where); on the screen: $(hand list | grep -E 'Win[A-C] |TextEdit ' | cut -d' ' -f1-3 | tr '\n' ';')"; }
keys() { local n b; n=$(grep -c KEY "$OUT/$1-keys.log"); hand type a b c; sleep 0.4; b=$(grep -c KEY "$OUT/$1-keys.log"); echo "$((b-n)) of 3"; [ $((b-n)) = 3 ]; }
for r in 1 2; do time_left || break
  try "from desktop 2 to a window on desktop 1 ($r)"; desk 2; hand raise WinC Gamma; had "there are two desktops" had_two; had "Gamma is in front" at WinC Gamma; had "this is desktop 2" eq "$(now)" "$TWO"; had "it is not desktop 1" not eq "$(now)" "$ONE"; to WinA Marble m a r b; saw "this is desktop 1" eq "$(now)" "$ONE"; saw "what is typed goes there" keys WinA
  try "from desktop 1 to a window on desktop 2 ($r)"; desk 1; hand raise WinA Marble; had "there are two desktops" had_two; had "Marble is in front" at WinA Marble; had "this is desktop 1" eq "$(now)" "$ONE"; to WinC Gamma g a m m; saw "this is desktop 2" eq "$(now)" "$TWO"; saw "what is typed goes there" keys WinC
done
section "G3 Command-Tab to full screen"
desk 1; hand raise WinA Marble; hand put WinA Marble AXFullScreen true; sleep 3; echo "    $(where)"
full() { hand spaces | tail -1 | grep -qE " $(now)\(full\)"; }
desk 1; hand raise WinB Beta; sleep 0.8
for r in 1 2; do time_left || break
  try "from the desktop to a window in full screen ($r)"; had "Beta is in front" at WinB Beta; had "a window is in full screen, on a desktop of its own" has "$(hand spaces | tail -1)" "\(full\)"; had "this is not a full screen" not full; to WinA Marble m a r b; saw "this is the full screen" full; saw "what is typed goes there" keys WinA
  try "from full screen to the desktop ($r)"; had "Marble is in front" at WinA Marble; had "this is a full screen" full; to WinB Beta b e t a; saw "this is the desktop" not full; saw "what is typed goes there" keys WinB
done
hand put WinA Marble AXFullScreen false >/dev/null; sleep 2; wquit WinA WinB WinC; desk 1
