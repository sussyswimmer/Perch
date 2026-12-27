# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-panel/common.sh
sudo systemsetup -settimezone America/New_York 2>/dev/null; date
start; for i in 1 2 3; do shot started-$i; sleep 2; done; closewin; textedit; W
for part in clips shelf again browsers calendar; do echo "--- part $part $(date +%T)"; source $Z/$part.sh; alive || { fail "Perch is not running after $part"; start; closewin; back; }; done
crashes; tail -5 "$OUT/perch-err.log"
