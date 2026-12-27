# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 12
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
