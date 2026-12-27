# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-panel/common.sh
date; start; closewin; textedit; W
source $Z/calc.sh; source $Z/seat-build.sh
for part in settings pops first updates license; do source $Z/$part.sh; alive || [ $part = updates ] || [ $part = license ] || { fail "Perch is not running after $part"; start; closewin; back; }; done
cat /tmp/seat-built; crashes; tail -5 "$OUT/perch-err.log"
