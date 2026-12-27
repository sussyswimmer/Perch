# Temporary: the drags as they were tried before, in the final version.
  away WinM right 1.2 900 300 0.6 0.4 6 "a window with a smallest size"; away WinM left 1.2 1000 300 0.6 0.4 3 "a window with a smallest size"; away WinM bottom 1.2 700 120 0.6 0.4 3 "a window with a smallest size"; away WinA right 1.2 900 300 0.6 0.4 4 "a smaller window"
  away WinM right 1.2 900 300 0.25 0.05 4 "a quick drag"; away WinA right 1.2 900 300 0.25 0.05 3 "a quick drag"; away WinM right 0.35 900 300 0.6 0.4 4 "right after the key"
  away WinS right 2.2 900 300 0.6 0.4 10 "a slow app"; away WinL right 1.2 900 300 0.6 0.4 8 "an app late at the start of the drag"
  away WinS right 2.2 900 300 0.25 0.05 4 "a quick drag of a slow app"
  # text TITLE-OF-APP WAIT : the pointer pulled over the text of a window in its half, which stays there
  for a in WinM WinS WinS; do time_left || break
    try "text chosen in the half, $a"; begin $a; do_ right 2.2; R=$(fr $a "$(title $a)"); had "it was placed" placed $a right; U0=$(grep -c "DOWN in" "$OUT/$a-keys.log"); f=($R)
    puppet drag $((${f[0]%.*}+150)) $((${f[1]%.*}+200)) $((${f[0]%.*}+650)) $((${f[1]%.*}+500)) 0.6 0.3; sleep 2; E=$(fr $a "$(title $a)"); echo "    $R then $E"
    did "the button went down in the window" test "$(grep -c "DOWN in" "$OUT/$a-keys.log")" -gt "$U0"; saw "it stays in its half" eq "$R" "$E"
  done
  for i in 1 2; do time_left || break
    try "given another size right after the drop ($i)"; begin WinA; do_ right 1.2; R=$(fr WinA "Alpha one"); had "it was placed" placed WinA right; pull WinA 900 300 0.6 0.4 hand set WinA "Alpha one" 400 250 620 430; E=$(fr WinA "Alpha one"); echo "    $R then $E"; did "it was dragged away" moved "$R" "$E"; saw "it keeps the new size" has "$E" ' 620 430$'
    corner() { local f; f=($(fr WinA "Alpha one")); BEFORE="${f[*]}"; puppet drag $((${f[0]%.*}+${f[2]%.*}-2)) $((${f[1]%.*}+${f[3]%.*}-2)) $((${f[0]%.*}+${f[2]%.*}-92)) $((${f[1]%.*}+${f[3]%.*}-72)) 0.4 0.1; AFTERIT=$(fr WinA "Alpha one"); }
    try "pulled smaller at its corner right after the drop ($i)"; begin WinA; do_ right 1.2; R=$(fr WinA "Alpha one"); had "it was placed" placed WinA right; pull WinA 900 300 0.6 0.4 corner; E=$(fr WinA "Alpha one"); echo "    $R, dropped $BEFORE, pulled $AFTERIT, then $E"; did "it was pulled smaller" not eq "$(echo $AFTERIT | cut -d' ' -f3-)" "$(echo $BEFORE | cut -d' ' -f3-)"; saw "it keeps the size it was pulled to" eq "$E" "$AFTERIT"
    try "given another size before the drag ($i)"; begin WinA; do_ right 1.2; had "it was placed" placed WinA right; hand set WinA "Alpha one" 900 200 800 600; sleep 0.4; R=$(fr WinA "Alpha one"); had "it has another size" has "$R" ' 800 600$'; pull WinA 900 300 0.6 0.4; E=$(fr WinA "Alpha one"); echo "    $R then $E"; did "it was dragged away" moved "$R" "$E"; saw "it keeps that size" has "$E" ' 800 600$'
    try "dropped at the left edge ($i)"; begin WinM; do_ right 1.2; R=$(fr WinM Big); had "it was placed" placed WinM right; pull WinM 1 500 0.6 0.4; E=$(fr WinM Big); echo "    $R then $E"; did "it was dragged away" moved "$R" "$E"; saw "it is in the left half" placed WinM left
  done
