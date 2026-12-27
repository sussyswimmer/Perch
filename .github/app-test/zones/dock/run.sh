# app: 0.19.0
# os: macos-15
# minutes: 40
. .github/app-test/zones/dock/d.sh
tools
defaults write com.apple.universalaccess reduceMotion -bool false
. $Z/part-last.sh
section "end"; quit; crashes; head -40 "$OUT/perch-err.log"; echo "FAILS $FAILS"
# run 1798372912
