# app: 4a3ec5efcb68a236fe17fe9911dec3ae93c69efb
# os: macos-15
# minutes: 12
source .github/app-test/zones/compile/checks.sh
start; alive && pass "opens" || fail "does not open"; shot opened; quit && pass "quits" || fail "does not quit"; crashes
