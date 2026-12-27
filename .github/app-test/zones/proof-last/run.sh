# app: 58457d4fd54f0594319abb4372dab6127945b651
# os: macos-15
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-last"; PWD0="$PWD"; Z0=.github/app-test/zones/proof-last; LIMIT=1440
TOOLS="see kit hand eye sound"; source "$Z/common.sh"
# Temporary: words that are spoken, a tiled window, what dictation says, then Mail.
source "$Z/part-words.sh"
room 60 "tiling" && source "$Z/part-tile.sh"
room 60 "what dictation says" && source "$Z/part-notes.sh"
room 200 "Mail" && source "$Z/part-mail.sh"
section "end"; kill $WATCH $WEB 2>/dev/null; quit; crashes; tail -5 "$OUT/perch-err.log"; tally 40
# run 1798387836
