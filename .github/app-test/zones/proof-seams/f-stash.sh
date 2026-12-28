# A stashed half dragged to an edge, and a window let go at the edge between two displays
section "a stashed half, dragged to an edge"
grab() { local f; f=($(w "$1")); puppet drag $((${f[0]%.*}+$2)) $((${f[1]%.*}+14)) "$3" "$4" "${5:-0.6}" "${6:-0.4}"; sleep 1.2; }
alpha; [ -n "$AREA" ] || area; restart; shut
stash_() { # stash_ HALF KEY HOVER-X TO-X PLACE
  local h; try "in the half $1, $2, brought out, dragged to the edge for $5, Size Before"; begin WinA "$HOME1"; had "it is where it began" eq "$F0" "$HOME1"; do_ $1; had "it is in the half" placed WinA $1; h=$(w WinA); rest; do_ $2 1.2; had "a strip of it shows" strip
  puppet move $3 500; sleep 1.4; echo "    out: $(w WinA)"; had "it came out" eye whole WinA "Alpha one"; grab WinA 350 $4 500; R=$(w WinA); did "it was dragged into the place" placed WinA $5; do_ restore 1.1; E=$(w WinA); echo "    $h, $R, $E"; saw "it is where it was at first" eq "$E" "$HOME1"; rest; }
stash_ left stashRight 1919 1 left; shot stash; stash_ right stashLeft 0 1918 right; stash_ left stashLeft 0 1918 right
section "let go at the edge between two displays"
ws() { puppet screens | grep -c visible; }
plug() { bin/vdisplay 1440 900 > "$OUT/vdisplay.txt" 2>&1 & V=$!; upto 6 eval '[ "$(ws)" = 2 ]'; sleep 2.5; echo "    screens: $(eye areas | tr '\n' ';')"; }
pull() { kill $V 2>/dev/null; wait $V 2>/dev/null; sleep 3; }
wquit WinL; wopen WinL --late 3 "Late:$(echo $HOME2 | tr ' ' ',')"
earlier() { echo "$1, then $2"; [[ -n "$2" && "$1" < "$2" ]]; }
late_() { # late_ X WHAT
  local f x y n; try "$2"; had "$SCREENS" eq "$(ws)" "$3"; begin WinL "$HOME2"; had "it is where it began" eq "$F0" "$HOME2"; do_ right 1.1; had "it is in the right half" placed WinL right; H=$(w WinL); f=($H); x=$((${f[0]%.*}+300)); y=$((${f[1]%.*}+14)); sleep 4; n=$(wc -l < "$OUT/WinL-keys.log")
  puppet drag $x $y $1 500 0.5 0.05; D1=$(python3 -c "import datetime; print(datetime.datetime.now().strftime('%H:%M:%S.%f')[:12])"); sleep 7; R=$(w WinL); A1=$(tail -n "+$((n+1))" "$OUT/WinL-keys.log" | grep "awake again" | head -1 | awk "{print \$1}"); echo "    let go at $D1; $(tail -n "+$((n+1))" "$OUT/WinL-keys.log" | grep -E 'MOVE|awake|UP' | tr '\n' ';' | cut -c1-200)"; echo "    $H then $R; $(tail -n "+$((n+1))" "$OUT/WinL-keys.log" | grep -cE ' (SET|GOT) ') changes, busy: $(tail -n "+$((n+1))" "$OUT/WinL-keys.log" | grep -c 'awake again')"
  did "the app was busy meanwhile" test "$(tail -n "+$((n+1))" "$OUT/WinL-keys.log" | grep -c 'awake again')" -ge 1; did "it was let go before the app answered" earlier "$D1" "$A1"; did "it left its place" not eq "$H" "$R"; }
plug; SCREENS="there are two screens"
for r in 1 2 3; do late_ 3 "out of the right half, let go at the edge to the other display ($r)" 2; saw "it has its own size again" has "$R" ' 1200 760$'; [ $r = 1 ] && shot between; done
pull; SCREENS="there is one screen"; late_ 1 "the same at an edge with nothing beside it" 1; saw "it has its own size again" has "$R" ' 1200 760$'
wquit WinL
