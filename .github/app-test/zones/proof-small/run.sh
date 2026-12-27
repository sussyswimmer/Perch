# app: cef2f6d86b61b0779c4d819da6f26e46d1426f02
# os: macos-15
# minutes: 25
Z="$PWD/.github/app-test/zones/proof-small"; LIMIT=1400
TOOLS="see kit hand eye sound tell"; source "$Z/common.sh"
# Temporary: small repairs. A place as people write it, two switches, a panel whose tile goes, words without a field, sound behind the lock, pictures.
room 200 "the cities" && source "$Z/part-city.sh"
room 200 "the tiles" && source "$Z/part-tiles.sh"
room 200 "the words" && source "$Z/part-words.sh"
room 200 "the sound" && source "$Z/part-lock.sh"
room 200 "the memory" && source "$Z/part-memory.sh"
room 60 "the real lock" && source "$Z/part-real-lock.sh"
section "end"; kill $WATCH 2>/dev/null; cp $M "$OUT/measure.txt"; force; crashes; tail -5 "$OUT/perch-err.log"; tally 25
