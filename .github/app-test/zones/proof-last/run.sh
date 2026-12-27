# app: 0fe1c09122791d854201b221089ad26a92021183
# os: macos-15
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-last"; PWD0="$PWD"; Z0=.github/app-test/zones/proof-last; LIMIT=1440
TOOLS="see kit hand eye sound"; source "$Z/common.sh"
# Temporary: words that are spoken, the bubble and the box over the dock, what dictation says, then Mail.
source "$Z/part-words.sh"
room 200 "the places over the dock" && source "$Z/part-place.sh"
room 60 "what dictation says" && source "$Z/part-notes.sh"
room 200 "Mail" && source "$Z/part-mail.sh"
section "end"; kill $WATCH $WEB 2>/dev/null; quit; crashes; tail -5 "$OUT/perch-err.log"; tally 36
