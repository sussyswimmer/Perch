# one key right after another, while the window is still on its way
section "D one key right after another"
defaults write $D tiling.gap -float 0; wquit WinA; alpha; [ -n "$AREA" ] || area; HALF="$(want left "$AREA")"; HALFR="$(want right "$AREA")"
# at least 20 points of the way were left, and 20 done, when the second key went down
way_() { local m; m=$(printf '%s\n' "$TWO" | sed -n 's/^between: //p'); echo "$m between [$1] and [$2]"; python3 -c "a,b,m=[list(map(float,s.split())) for s in ('$1','$2','$m')]; d=lambda p: abs(p[0]-m[0])+abs(p[1]-m[1]); raise SystemExit(0 if min(d(a),d(b))>=20 else 1)" 2>/dev/null; }
two() { TWO=$(eye two "$(code $1)" 0 "$(code $2)" WinA "Alpha one"); echo "$TWO" | sed 's/^/    /'; did "WinA was in front" has "$TWO" 'in front WinA'; }
strip() { between "$(eye strip WinA "Alpha one")" 5 40; }
for r in 1 2; do time_left "a second key while the window glides, round $r" || break
  try "Left Half, at once stashed at the left edge, Size Before ($r)"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; rest; two left stashLeft; did "it was still on its way" way_ "$HOME1" "$HALF"; did "a strip of it shows" strip; [ $r = 1 ] && shot quick-stashed; saw "it has the size of the half" has "$(w WinA)" " ${HALF#* * }\$"; do_ restore 1.1; saw "it is where it was at first" eq "$(w WinA)" "$HOME1"
  try "Right Half, at once stashed at the right edge, Undo twice ($r)"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; rest; two right stashRight; did "it was still on its way" way_ "$HOME1" "$HALFR"; did "a strip of it shows" strip; do_ undo 1.1; [ $r = 1 ] && shot quick-back; saw "it is in the right half" eq "$(w WinA)" "$HALFR"; do_ undo 1.1; saw "a second Undo: where it was at first" eq "$(w WinA)" "$HOME1"
  try "Size Before, at once stashed, Size Before ($r)"; begin WinA; do_ left 1.1; had "it is in the left half" eq "$(w WinA)" "$HALF"; rest; two restore stashLeft; did "it was still on its way" way_ "$HALF" "$HOME1"; did "a strip of it shows" strip; do_ restore 1.1; saw "it is where it was at first" eq "$(w WinA)" "$HOME1"
  try "Left Half, at once Right Half, Size Before ($r)"; begin WinA; had "it is where it began" eq "$F0" "$HOME1"; two left right; did "it was still on its way" way_ "$HOME1" "$HALF"; saw "it is in the right half" eq "$(w WinA)" "$HALFR"; do_ restore 1.1; saw "it is where it was at first" eq "$(w WinA)" "$HOME1"
done
