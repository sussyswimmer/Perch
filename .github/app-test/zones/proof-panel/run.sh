# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-panel/common.sh
date; start; closewin; textedit; W
part() { echo "--- part $1 $(date +%T)"; source $Z/$1.sh; }
part calc; part seat-build
for p in clips forty settings first; do part $p; alive || { fail "Perch is not running after $p"; start; closewin; back; }; done
part updates; part license
quit; [ -d "$HOME/work/rig.app" ] && { rm -rf /Applications/Perch.app; mv "$HOME/work/rig.app" /Applications/Perch.app; rm -f "$SUP/license.json"; }
start; closewin; textedit; part browsers
cat /tmp/seat-built; crashes; tail -5 "$OUT/perch-err.log"
