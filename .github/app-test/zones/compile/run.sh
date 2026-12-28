# app: f7041d84198fd01a756325965a3c1a984ee3b54f
# os: macos-15 macos-26
# minutes: 15
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
