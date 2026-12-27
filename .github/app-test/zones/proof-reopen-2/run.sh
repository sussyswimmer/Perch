# app: 3eb367c6b39534b30387f0151b18a6fc2f43ab42 41877dbfeee4f3adc01b7ccdd4124296593c7c48
# os: macos-15 macos-26
# minutes: 25
Z=.github/app-test/zones/proof-reopen-2; export BUDGET=1250 PYTHONDONTWRITEBYTECODE=1
# The version before only gets the new cases, to show that they can fail.
grep -q "static func birth" src/Sources/Perch/FinderTweaks.swift && echo "the repaired version" || { echo "the version before"; export ONLY="ejected|quit"; }
swiftc -O $Z/eye.swift -o bin/eye 2>&1 | grep -A6 error:; [ -x bin/eye ] || fail "the eye did not compile"
bin/eye watch > "$OUT/eye.txt" 2>&1 & EYE=$!
python3 -u $Z/main.py || FAILS=$((FAILS+1))
kill $EYE; section "end"; crashes; head -30 "$OUT/perch-err.log"
