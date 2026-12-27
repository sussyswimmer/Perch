. $Z/part-displays.sh
. $Z/part-looks.sh
section "end"; quit; crashes; head -40 "$OUT/perch-err.log"; echo "FAILS $FAILS"
