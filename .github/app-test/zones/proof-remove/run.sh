# app: 3084018d46610da9092c27cfa19a90034a595d15
# os: macos-15
# minutes: 25
# Uninstall, Reset and Cleanup while an app is opened, an app that is a link, a reset of which something stays, and the edge
# tiling of macOS after Perch ended in every way it can.
source .github/app-test/zones/proof-remove/tools.sh; source $ZD/judge.sh
for part in b-apps d-clean a-tiles; do echo; echo "##### $part $(date +%T)"; source $ZD/$part.sh; done
section "end"; tally 27; crashes; head -20 "$OUT/perch-err.log"
