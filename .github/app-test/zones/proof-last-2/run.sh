# app: 0fe1c09122791d854201b221089ad26a92021183
# os: macos-15
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-last-2"; LIMIT=1440
TOOLS="see kit hand eye sound web"; source "$Z/common.sh"
# Temporary: the volume of Safari, an area picture when macOS does not answer, Carrier in the middle of a picture, notices.
source "$Z/part-sound.sh"
room 150 "the area picture" && source "$Z/part-cover.sh"
room 150 "Carrier" && source "$Z/part-carrier.sh"
room 100 "the notices" && source "$Z/part-notes2.sh"
section "end"; kill $WATCH 2>/dev/null; quit; crashes; tail -5 "$OUT/perch-err.log"; tally 34
