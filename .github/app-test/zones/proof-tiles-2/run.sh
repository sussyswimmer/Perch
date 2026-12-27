# app: 3291400a91b825eac84c3efb4b51089f52bb20c5
# os: macos-15
# minutes: 25
Z=.github/app-test/zones/proof-tiles-2; export BUDGET=1370 PYTHONDONTWRITEBYTECODE=1
for t in tk wins; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A6 error:; done
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h $Z/vd.swift -o bin/vd 2>&1 | grep -A6 error:
ls bin; [ -x bin/tk ] && [ -x bin/vd ] && [ -x bin/wins ] || fail "a tool did not compile"
python3 -u $Z/main.py pulls:5 swaps:3 stay:3 wide:6 many:5 numbers:2 below:1 again:4 system:0 || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
