# app: 4a3ec5efcb68a236fe17fe9911dec3ae93c69efb
# os: macos-26
# minutes: 43
source .github/app-test/zones/compile/checks.sh
source .github/app-test/zones/fixed/w1.sh
source .github/app-test/zones/fixed/dock.sh
section "end"; crashes; head -40 "$OUT/perch-err.log"
