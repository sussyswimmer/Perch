# app: 0.19.0
# os: macos-26
# minutes: 25
. .github/app-test/zones/dock/d.sh
tools
. $Z/part-ui.sh
. $Z/part-folders.sh
. $Z/part-library.sh
section "end"; kill $WEB; quit; crashes; head -40 "$OUT/perch-err.log"; echo "FAILS $FAILS"
