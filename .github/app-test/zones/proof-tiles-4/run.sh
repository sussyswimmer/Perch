# app: dc7e315110a6d1f6f593fce8b203a2d916636baf
# os: macos-15
# minutes: 25
Z=.github/app-test/zones/proof-tiles-4; export BUDGET=1380 PYTHONDONTWRITEBYTECODE=1
for t in tk wins; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A6 error:; done
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h $Z/vd.swift -o bin/vd 2>&1 | grep -A6 error:
ls bin; [ -x bin/tk ] && [ -x bin/vd ] && [ -x bin/wins ] || fail "a tool did not compile"
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false; defaults write com.apple.finder WarnOnEmptyTrash -bool false; killall Finder; sleep 2
bin/tk motion; defaults write com.apple.universalaccess reduceMotion -bool false; sleep 1; bin/tk motion
python3 -u $Z/main.py r.loss:3 r.keys:2 d.resting:6 d.many:5 d.stay:3 d.pulls:5 d.numbers:2 d.second_card:1 r.moves:2 r.huge:1 d.wide:1 || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
