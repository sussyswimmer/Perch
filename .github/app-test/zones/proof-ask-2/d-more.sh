# Temporary: drags that leave the window at once, and a window that something else had moved. d-more TIMES
downs() { grep -c "DOWN in" "$OUT/$1-keys.log"; }
# leap APP X Y X Y ... : its title bar held, the pointer straight into the menu bar above it, then on to the other points
leap() {
  local a=$1 f x; shift; f=($(fr $a "$(title $a)")); x=$((${f[0]%.*}+500)); [ $a = WinA ] && x=$((${f[0]%.*}+350)); T=$((T+1)); echo "    under $x 4: $(puppet at $x 4 | cut -c1-90)"
  LEAP=$(hand leap $x $((${f[1]%.*}+14)) $x 4 "$@"); echo "    $(echo "$LEAP" | tr '\n' ',')"; sleep 1.5
}
for i in $(seq 1 $1); do time_left || break
  try "up into the menu bar first, then down ($i of $1)"; begin WinM; had "it is where it began" has "$F0" " 1200 760\$"; do_ right 1.2; R=$(fr WinM Big); had "it was placed" placed WinM right
  leap WinM 1250 70 1100 150 950 230 900 300; E=$(fr WinM Big); echo "    $R then $E"; did "the pointer was in the menu bar with the button down" has "$LEAP" '^pointer 1320 [34] down$'; did "the button was let go" has "$LEAP" '^released$'; did "it was dragged away" moved "$R" "$E"; saw "it has its first size again" has "$E" ' 1200 760$' || shot up-$i
  try "up into the menu bar first, then to the left edge ($i of $1)"; begin WinM; do_ right 1.2; R=$(fr WinM Big); had "it was placed" placed WinM right
  leap WinM 1250 70 900 200 500 350 120 480 1 500; E=$(fr WinM Big); echo "    $R then $E"; did "the pointer was in the menu bar with the button down" has "$LEAP" '^pointer 1320 [34] down$'; did "it was at the left edge with the button down" has "$LEAP" '^pointer [01] 500 down$'; did "the button was let go" has "$LEAP" '^released$'; did "it was dragged away" moved "$R" "$E"; saw "it is in the left half" placed WinM left || shot upleft-$i
  try "a window anywhere, up into the menu bar first, then to the left edge ($i of $1)"; begin WinA; R=$F0; had "it is where it began" has "$R" ' 701 503$'
  leap WinA 600 70 400 200 200 350 100 480 1 500; E=$(fr WinA "Alpha one"); echo "    $R then $E"; did "the pointer was in the menu bar with the button down" has "$LEAP" '^pointer 653 [34] down$'; did "it was at the left edge with the button down" has "$LEAP" '^pointer [01] 500 down$'; did "the button was let go" has "$LEAP" '^released$'; did "it was dragged away" moved "$R" "$E"; saw "it is in the left half" placed WinA left || shot upany-$i
  for a in WinM WinS; do time_left || break
    try "moved 25 points by something else, then a word chosen in it, $a ($i of $1)"; [ "$(qs)" = 0 ] || clearq; begin $a; do_ right 2.2; had "no question is in the way" eq "$(qs)" 0; R=($(fr $a "$(title $a)")); had "it was placed" placed $a right
    hand set $a "$(title $a)" 845 ${R[1]} ${R[2]} ${R[3]}; sleep 1; NUDGED=$(fr $a "$(title $a)"); had "it stands 25 points to the right" eq "$NUDGED" "845 ${R[1]} ${R[2]} ${R[3]}"; U0=$(downs $a)
    puppet drag 995 325 1035 325 0.4 0.3; sleep 2; E=$(fr $a "$(title $a)"); echo "    $NUDGED then $E"
    did "the button went down in it" test "$(downs $a)" -gt "$U0"; saw "it stays as it is" eq "$NUDGED" "$E" || shot nudged-$a-$i
  done
done
try "moved 25 points by something else, then dragged away"; begin WinM; do_ right 1.2; R=($(fr WinM Big)); had "it was placed" placed WinM right; hand set WinM Big 845 ${R[1]} ${R[2]} ${R[3]}; sleep 0.5; NUDGED=$(fr WinM Big); had "it stands 25 points to the right" has "$NUDGED" '^845 '; pull WinM 900 300 0.6 0.4; E=$(fr WinM Big); did "it was dragged away" moved "$NUDGED" "$E"; echo "NOTE moved by something else, then dragged away: $NUDGED then $E"
