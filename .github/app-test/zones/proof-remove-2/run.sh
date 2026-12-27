# app: 3e941e36a54e883bbcba91c8a1f08d1d0c3b1d92
# os: macos-15
# minutes: 25
# Uninstall, Reset and Cleanup while an app is opened, an app that is a link, a reset of which something stays, and the edge
# tiling of macOS after Perch ended in every way it can.
source .github/app-test/zones/proof-remove-2/tools.sh; source $ZD/judge.sh
for part in b-apps d-clean a-tiles; do echo; echo "##### $part $(date +%T)"; source $ZD/$part.sh; done
section "end"; tally 39; crashes; head -20 "$OUT/perch-err.log"
