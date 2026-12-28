# app: b2d1fdcfa6e5414ceca0728fbe47ea31ae5244c3
# os: macos-15 macos-26
# minutes: 15
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
