# app: c59545608ffa9dbf40573fb5d21bb1a5d213c0b1
# os: macos-15
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-last"; PWD0="$PWD"; Z0=.github/app-test/zones/proof-last; LIMIT=1445
TOOLS="see kit hand eye sound web"; source "$Z/common.sh"
# Temporary: words that are spoken, the volume of Safari, Carrier in the middle of a picture, a tiled window, what dictation says, then Mail.
source "$Z/part-words.sh"
room 170 "the volume of Safari" && source "$Z/part-sound.sh"
room 90 "Carrier" && source "$Z/part-carrier.sh"
room 60 "the live choice" && source "$Z/part-live.sh"
room 60 "tiling" && source "$Z/part-tile.sh"
room 60 "what dictation says" && source "$Z/part-notes.sh"
room 200 "Mail" && source "$Z/part-mail.sh"
section "end"; kill $WATCH $WEB 2>/dev/null; quit; crashes; tail -5 "$OUT/perch-err.log"; tally 50
# run 1798387836
