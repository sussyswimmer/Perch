# app: de93b95913c79e6bc1d5969dcfa4163f6f72efca
# os: macos-15
# minutes: 25
. .github/app-test/zones/proof-cards/common.sh
sw_vers | tr '\n' ' '; echo; echo "started $(date +%T)"
. $PZ/again.sh
section end
alive && pass "still runs" || fail "gone"; quit; crashes; head -30 "$OUT/perch-err.log"; echo "ended $(date +%T)"
