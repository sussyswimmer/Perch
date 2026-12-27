# app: 3291400a91b825eac84c3efb4b51089f52bb20c5
# os: macos-15
# minutes: 25
# What can lose something: uninstalling, cleaning, files moved from Finder. Then the Updates tab and what Perch changes in macOS.
source .github/app-test/zones/proof-system/tools.sh; source $ZD/judge.sh
for part in a-apps b-clean c-finder d-updates e-keys; do echo; echo "##### $part $(date +%T)"; source $ZD/$part.sh; done
section "end"; tally 40; crashes; head -20 "$OUT/perch-err.log"
