# app: 1c02ccb214c2bc1b4428e44024e315e1e2f9649c
# os: macos-15 macos-26
# minutes: 25
Z=.github/app-test/zones/proof-dock-2; export PYTHONDONTWRITEBYTECODE=1
for t in tk wins; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A6 error:; done
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h $Z/vd.swift -o bin/vd 2>&1 | grep -A6 error:
swiftc -O $Z/look/main.swift src/Sources/Perch/CalendarIcon.swift -o bin/iconlook 2>&1 | grep -A6 error:
ls bin; [ -x bin/tk ] && [ -x bin/vd ] && [ -x bin/wins ] && [ -x bin/iconlook ] || fail "a tool did not compile"
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false; defaults write com.apple.finder WarnOnEmptyTrash -bool false; killall Finder; sleep 2
defaults write com.apple.universalaccess reduceMotion -bool false; sleep 1; tk motion
source $Z/survey.sh
for k in launcher.guideShown launcher.enabled; do defaults write $D $k -bool true; done
P="k.trash:9 k.calendar:8 k.ways:4 k.edge_:3 k.stand:3 k.dates:5 k.gone:2 k.second:2 k.ends:4"
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] && P="k.trash:9 k.style_:2 k.calendar:8 k.ways:4 k.edge_:3 k.stand:3 k.dates:5 k.gone:2 k.second:2 k.ends:4"
export BUDGET=$((1410 - SECONDS)); echo "$BUDGET s for the tests"
python3 -u $Z/main.py $P || FAILS=$((FAILS+1))
section "end"; crashes; cp /tmp/perch-trace.log "$OUT/trace.log" 2>/dev/null; grep CHECK "$OUT/trace.log" | sort -t' ' -k5 -n | tail -5; head -30 "$OUT/perch-err.log"
