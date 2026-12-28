# app: cf3adf8626665de2faa02ce6fc680a685993e008
# os: macos-15 macos-26
# minutes: 15
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
