# app: 7d2e74581fc0dd28c2d09471f9321064350d475f
# os: macos-15 macos-26
# minutes: 24
Z=.github/app-test/zones/proof-reopen; export BUDGET=1150 PYTHONDONTWRITEBYTECODE=1
swiftc -O $Z/eye.swift -o bin/eye 2>&1 | grep -A6 error:; [ -x bin/eye ] || fail "the eye did not compile"
bin/eye watch > "$OUT/eye.txt" 2>&1 & EYE=$!
python3 -u $Z/main.py || FAILS=$((FAILS+1))
kill $EYE; section "end"; crashes; head -30 "$OUT/perch-err.log"
