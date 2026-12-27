# app: 57f9f63bf7a1ef3be7b3fe85caf416324ba2fe87
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-panel/common.sh
date; start; closewin; textedit; W
part() { echo "--- part $1 $(date +%T)"; source $Z/$1.sh; }
for p in calc now updates browsers record; do part $p; alive || { [ $p = updates ] || fail "Perch is not running after $p"; start; closewin; back; }; done
crashes; cat "$OUT/perch-err.log" | tail -8; date
