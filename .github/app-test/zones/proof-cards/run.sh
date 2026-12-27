# app: 9e29b54b6ed9351ce46deb2a393cb0ab84181bb4
# os: macos-26
# minutes: 25
. .github/app-test/zones/proof-cards/common.sh
sw_vers | tr '\n' ' '; echo; echo "started $(date +%T)"
. $PZ/final.sh
section end
alive && pass "still runs" || fail "gone"; quit; crashes; head -30 "$OUT/perch-err.log"; echo "ended $(date +%T)"
# run 1798389526
# run 1798392576
