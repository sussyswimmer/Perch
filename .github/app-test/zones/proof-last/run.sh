# app: 4fe44ef350b747680b531bc25348bba8046b80cd
# os: macos-15
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-last"; PWD0="$PWD"; Z0=.github/app-test/zones/proof-last; LIMIT=1445
TOOLS="see kit hand eye sound web taps"; source "$Z/common.sh"
# Temporary: words that are spoken, the volume of Safari, Carrier in the middle of a picture, Mail, the live choice, a tiled window, what dictation says, the notices that are left.
source "$Z/part-words.sh"
room 200 "the volume of Safari" && source "$Z/part-sound.sh"
room 90 "Carrier" && source "$Z/part-carrier.sh"
room 260 "Mail" && source "$Z/part-mail.sh"
room 40 "the live choice" && source "$Z/part-live.sh"
room 60 "tiling" && source "$Z/part-tile.sh"
room 60 "what dictation says" && source "$Z/part-notes.sh"
room 80 "the notices that are left" && source "$Z/part-notices.sh"
section "end"; kill $WATCH $WEB 2>/dev/null; quit; crashes; tail -5 "$OUT/perch-err.log"; tally 32
