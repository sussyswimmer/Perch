# app: 1f8ac2d33160ccd79ea55ab5fb1f9853c4bcd29c
# os: macos-15
# minutes: 25
Z=.github/app-test/zones/proof-tiles-3; export BUDGET=1380 PYTHONDONTWRITEBYTECODE=1
for t in tk wins; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A6 error:; done
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h $Z/vd.swift -o bin/vd 2>&1 | grep -A6 error:
ls bin; [ -x bin/tk ] && [ -x bin/vd ] && [ -x bin/wins ] || fail "a tool did not compile"
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false; defaults write com.apple.finder WarnOnEmptyTrash -bool false; killall Finder; sleep 2
python3 -u $Z/main.py r.loss:3 r.keys:2 r.moves:2 r.folders:4 r.bin:1 r.late:1 r.panel:1 r.addlink:1 d.pulls:1 d.hover:0 d.stay:3 d.wide:6 d.many:5 d.numbers:2 d.second_card:1 || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
