# app: 7394a02e2b2bafc1f3f62bc50fb6512473e6dc26
# os: macos-26
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-small-2"; LIMIT=1400
TOOLS="see kit hand eye sound tell"; source "$Z/common.sh"
# Temporary: the finished small repairs on the newest macOS. Words without a text field, a place as people write it, a panel, sound behind the lock.
room 300 "the pages of Safari" && source "$Z/part-safari.sh"
room 200 "other apps" && source "$Z/part-apps.sh"
room 120 "the cities" && source "$Z/part-city.sh"
room 80 "the panel" && source "$Z/part-panel.sh"
room 200 "the sound" && source "$Z/part-lock.sh"
section "end"; kill $WATCH 2>/dev/null; cp $M "$OUT/measure.txt"; force; crashes; tail -5 "$OUT/perch-err.log"; tally 30
