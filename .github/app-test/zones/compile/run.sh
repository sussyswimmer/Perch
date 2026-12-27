# app: 388e509d6e50ebccb685f57b4b2fe1ce42ac5364
# os: macos-15
# minutes: 12
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
