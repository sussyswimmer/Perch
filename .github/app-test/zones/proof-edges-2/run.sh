# app: 68ed4967a3de2bf32e89cf93fee858aded23f1ef 92ab95d59461d8a31e98988a1004d33e4a1095a9
# os: macos-15 macos-26
# minutes: 25
# What the three edges still left: the end of a closing folder, a second click beside it, a window key while Perch starts in a slow app and with a second press.
Z=.github/app-test/zones/$ZONE; export PYTHONDONTWRITEBYTECODE=1 LC_ALL=en_US.UTF-8; echo "the app is $(git -C src rev-parse HEAD)"
for t in tk wins reel eye hand begin; do swiftc -O $Z/$t.swift -o bin/$t > "$HOME/build-$t.txt" 2>&1 & done
swiftc -O -import-objc-header .github/app-test/VirtualDisplay.h $Z/vd.swift -o bin/vd > "$HOME/build-vd.txt" 2>&1 & wait
for t in tk wins reel eye hand begin vd; do [ -x bin/$t ] || { fail "the tool $t did not compile"; grep -A6 error: "$HOME/build-$t.txt" | head -40; }; done
defaults write com.apple.universalaccess reduceMotion -bool false; sleep 1; tk motion
python3 $Z/approval.py rig "$PWD/bin/reel" test.Reel "file:///Applications/Reel.app/" /bin/bash; killall -9 replayd 2>/dev/null; sleep 1
guard 40 reel ok "$OUT" || fail "this Mac cannot record its display"
export REEL=tool BUDGET=$((1410 - SECONDS)); echo "$BUDGET s for the tests"
python3 -u $Z/main.py ${PARTS:-closing:2 starts:18 folders:2 second:1} || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
