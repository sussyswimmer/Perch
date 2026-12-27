# app: af4a5f9e17e0fec56073f86be63fd130df557409
# os: macos-26 macos-15
# minutes: 12
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
