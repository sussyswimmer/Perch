# Temporary: a window put at an edge by Perch and dragged away gets its first size back. 
MINW=1100x700
section "windows for the drags"
defaults write $D tiling.gap -float 0; defaults write $D tiling.animate -bool true; start; shut
wopen WinA "Alpha one:300,200,700,500"; hand raise WinA "Alpha one"; for i in 1 2 3 4 5; do do_ maximize; AREA=$(fr WinA "Alpha one"); has "$AREA" ' 1920 ' && break; sleep 1; done; echo "area $AREA, Reduce Motion $(still)"
wopen WinM "Big:200,150,1200,760;min=$MINW"; wopen WinS --slow 0.3 "Slow:200,150,1200,760;min=$MINW"; wopen WinL --late 0.8 "Late:200,150,1200,760;min=$MINW"
title() { case $1 in WinA) echo "Alpha one";; WinM) echo Big;; WinS) echo Slow;; WinL) echo Late;; esac; }
size() { [ "$1" = WinA ] && echo "701 503" || echo "1200 760"; }
begin() { if [ $1 = WinA ]; then hand set WinA "Alpha one" 303 207 701 503; else hand set $1 "$(title $1)" 200 150 1200 760; fi; hand raise $1 "$(title $1)"; sleep 0.2; [ $1 = WinS ] && sleep 0.6; F0=$(fr $1 "$(title $1)"); }
placed() { if [ $1 = WinA ]; then eq "$(fr WinA "Alpha one")" "$(want $2 "$AREA")"; else python3 $Z/tile.py fit $2 "$AREA" 0 "$(fr $1 "$(title $1)")" $MINW; fi; }
moved() { python3 -c "a,b=[list(map(float,s.split())) for s in ('$1','$2')]; print(a,b); raise SystemExit(0 if abs(a[0]-b[0])+abs(a[1]-b[1])>60 else 1)"; }
T=0
# pull APP X Y SECONDS HOLD [then command...] : by its title bar from where it is now, every place written down
pull() {
  local a=$1 x=$2 y=$3 s=$4 h=$5 f; shift 5; f=($(fr $a "$(title $a)")); T=$((T+1)); hand track $a "$(title $a)" 12 > "$OUT/track-$T.txt" & TR=$!; sleep 0.3
  puppet drag $((${f[0]%.*}+500)) $((${f[1]%.*}+14)) $x $y $s $h; [ $# -gt 0 ] && "$@"; sleep "${AFTER:-1.5}"; kill $TR 2>/dev/null; wait $TR 2>/dev/null
}
# away APP EDGE WAIT X Y SECONDS HOLD TIMES WORDS
away() {
  local a=$1 e=$2 w=$3 x=$4 y=$5 s=$6 h=$7 n=$8 t="$9" i; t="$t: $e, dragged away"
  for i in $(seq 1 $n); do time_left || return
    try "$t ($i of $n)"; begin $a; had "it is where it began" has "$F0" " $(size $a)\$"; do_ $e $w; R=$(fr $a "$(title $a)")
    if [ "$w" = 0.35 ]; then had "it is on its way or there" moved "$F0" "$R"; else had "it was placed" placed $a $e; fi
    [ $a = WinS ] && { WAITS=$(hand waits WinS Slow 5); echo "    the slow app took $WAITS ms to answer"; had "the app is slow to answer" test "$WAITS" -ge 100; }
    A0=$(grep -c "awake again" "$OUT/$a-keys.log"); pull $a $x $y $s $h; E=$(fr $a "$(title $a)"); echo "    $R then $E, track $T"; did "it was dragged away" moved "$R" "$E"
    [ $a = WinL ] && did "the app was late" test "$(grep -c "awake again" "$OUT/$a-keys.log")" -gt "$A0"
    saw "it has its first size again" has "$E" " $(size $a)\$" || { [ $OK = 1 ] && { tail -7 "$OUT/track-$T.txt" | sed 's/^/      /'; tail -8 "$OUT/$a-keys.log" | sed 's/^/      app: /'; shot lost-$T; }; }
  done
}
