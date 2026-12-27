# app: 741cec5b620e91248bdef52d013bcf8b4fc682b1
# os: macos-15
# minutes: 12
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
