# app: 3291400a91b825eac84c3efb4b51089f52bb20c5
# os: macos-15
# minutes: 25
Z=.github/app-test/zones/proof-tiles; export BUDGET=1370 PYTHONDONTWRITEBYTECODE=1
for t in tk wins; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A6 error:; done
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h $Z/vd.swift -o bin/vd 2>&1 | grep -A6 error:
ls bin; [ -x bin/tk ] && [ -x bin/vd ] && [ -x bin/wins ] || fail "a tool did not compile"
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false; defaults write com.apple.finder WarnOnEmptyTrash -bool false; killall Finder; sleep 2
python3 -u $Z/main.py loss:7 links:2 two:1 broken:3 newer:2 shut:2 away:3 moves:8 second:5 bin:3 folders:9 addlink:2 || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
# run 1798384170
