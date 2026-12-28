# app: f7041d84198fd01a756325965a3c1a984ee3b54f
# os: macos-15 macos-26
# minutes: 25
# The dock, the notch panel and Settings, on the merged version. For another version only the first line changes.
Z=.github/app-test/zones/$ZONE; export PYTHONDONTWRITEBYTECODE=1 LC_ALL=en_US.UTF-8
for t in tk wins; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A6 error: & done
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h $Z/vd.swift -o bin/vd 2>&1 | grep -A6 error: &
swiftc -O $Z/look/main.swift src/Sources/Perch/CalendarIcon.swift -o bin/iconlook 2>&1 | grep -A6 error:; wait
ls bin; [ -x bin/tk ] && [ -x bin/vd ] && [ -x bin/wins ] && [ -x bin/iconlook ] || fail "a tool did not compile"
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false; defaults write com.apple.finder WarnOnEmptyTrash -bool false; killall Finder; sleep 2
defaults write com.apple.universalaccess reduceMotion -bool false; sleep 1; tk motion
source $Z/survey.sh
for k in launcher.guideShown launcher.enabled; do defaults write $D $k -bool true; done
# What the merge can break most stands first. The end is in another order on macOS 26, so that each part is reached on one of the two.
P="first:5 stand:2 hide:2 second:3 folders:6 search:4 calc:2 calendar:2"
if [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ]; then P="$P widgets:3 cards:5 notch:7 music:1 tiles:11"; else P="$P tiles:11 notch:7 cards:5 music:1 widgets:3"; fi
export BUDGET=$((1410 - SECONDS)); echo "$BUDGET s for the tests"
python3 -u $Z/main.py $P || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
