# app: 0.19.0
# os: macos-15
# minutes: 40
. .github/app-test/zones/dock/d.sh
tools
. $Z/part-group.sh
defaults write com.apple.universalaccess reduceMotion -bool false; echo "reduce motion: $(defaults read com.apple.universalaccess reduceMotion)"
. $Z/part-hits.sh
. $Z/part-displays.sh
. $Z/part-looks.sh
section "end"; kill $WEB; quit; crashes; head -40 "$OUT/perch-err.log"; echo "FAILS $FAILS"
