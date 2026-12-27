# Twenty drags out of a place Perch gave: the first size comes back.
section "C twenty drags"
wopen WinL --late 0.8 "Late:200,150,1200,760;min=$MINW"
# away APP ACTION X Y SECONDS HOLD TIMES
away() { local a=$1 e=$2 i; for i in $(seq 1 $7); do time_left 1000 || return
  try "$a, $e, dragged away in $5 s ($i of $7)"; begin $a; had "it is where it began" eq "$F0" "$(home $a)"; do_ $e 1.1; R=$(w $a); had "it was placed" placed $a $e 0; A0=$(grep -c "awake again" "$OUT/$a-keys.log")
  grab $a 500 $3 $4 $5 $6; [ $a = WinL ] && { sleep 0.8; did "the app was late" test "$(grep -c "awake again" "$OUT/$a-keys.log")" -gt "$A0"; }; E=$(w $a); echo "    $R then $E"; did "it was dragged away" moved "$R" "$E"
  saw "it has its first size again" has "$E" " $(size $a)\$" || shot lost; saw "its title bar is within reach" eye reach $a "$(title $a)"
done; }
away WinM right 900 300 0.6 0.4 5; away WinM left 1000 300 0.6 0.4 3; away WinM bottom 700 120 0.6 0.4 3; away WinA right 900 300 0.6 0.4 3; away WinM right 900 300 0.25 0.05 2; away WinA left 900 300 0.25 0.05 2; away WinL right 900 300 0.6 0.4 2
wquit WinL
