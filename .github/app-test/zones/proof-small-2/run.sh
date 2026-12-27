# app: 7394a02e2b2bafc1f3f62bc50fb6512473e6dc26
# os: macos-15 macos-26
# minutes: 15
Z="$PWD/.github/app-test/zones/proof-small-2"; LIMIT=800
TOOLS="see kit hand eye tell"; source "$Z/common.sh"
# Temporary: what the run before left open. A line in a pane of System Settings, the search of the App Store, Safari just opened.
source "$Z/part-safari.sh"; source "$Z/part-apps.sh"
section "end"; kill $WATCH 2>/dev/null; cp $M "$OUT/measure.txt"; force; crashes; tail -5 "$OUT/perch-err.log"; tally 10
