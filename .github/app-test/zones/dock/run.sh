# app: 0.19.0
# os: macos-26
# minutes: 40
. .github/app-test/zones/dock/d.sh
tools
defaults write com.apple.universalaccess reduceMotion -bool false; echo "reduce motion: $(defaults read com.apple.universalaccess reduceMotion)"
. $Z/part-hits.sh
. $Z/part-displays.sh
. $Z/part-looks.sh
section "end"; quit; crashes; head -40 "$OUT/perch-err.log"; echo "FAILS $FAILS"
