# app: f7041d84198fd01a756325965a3c1a984ee3b54f 6ba2d5f211f933d5dc5f167cf3e13170c5921e6d
# os: macos-15 macos-26
# minutes: 25
# The three edges of dock and windows: an open folder on the display, Escape right after Settings was closed, a window key while Perch starts.
Z=.github/app-test/zones/$ZONE; export PYTHONDONTWRITEBYTECODE=1 LC_ALL=en_US.UTF-8; echo "the app is $(git -C src rev-parse HEAD)"
[ -f src/Sources/Perch/EdgeProbe.swift ] && export MEASURE=1; echo "made for measuring: ${MEASURE:-no}"
for t in tk wins reel eye hand; do swiftc -O $Z/$t.swift -o bin/$t > "$HOME/build-$t.txt" 2>&1 & done; wait
for t in tk wins reel eye hand; do [ -x bin/$t ] || { fail "the tool $t did not compile"; grep -A6 error: "$HOME/build-$t.txt" | head -40; }; done
defaults write com.apple.universalaccess reduceMotion -bool false; sleep 1; tk motion
python3 $Z/approval.py rig "$PWD/bin/reel" test.Reel "file:///Applications/Reel.app/" /bin/bash; killall -9 replayd 2>/dev/null; sleep 1
# Can this Mac record its display? As a tool of this shell, or else as an app of its own that is allowed to.
if guard 40 reel ok "$OUT"; then export REEL=tool; else
  A=/Applications/Reel.app; mkdir -p $A/Contents/MacOS; cp bin/reel $A/Contents/MacOS/Reel
  python3 -c "import plistlib; plistlib.dump(dict(CFBundleName='Reel', CFBundleIdentifier='test.Reel', CFBundleExecutable='Reel', CFBundlePackageType='APPL', CFBundleVersion='1', LSUIElement=True, NSHighResolutionCapable=True), open('$A/Contents/Info.plist', 'wb'))"; codesign -s - --force $A
  SYS="/Library/Application Support/com.apple.TCC/TCC.db"
  for s in Accessibility ScreenCapture PostEvent; do sudo sqlite3 "$SYS" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCService$s','test.Reel',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; done; sudo killall tccd; killall tccd; sleep 1
  guard 60 open -W -n -a $A --stdout /tmp/ok.txt --stderr /tmp/ok.txt --args ok "$OUT"; cat /tmp/ok.txt; grep -q "the recording: ok" /tmp/ok.txt && export REEL=app || fail "this Mac cannot record its display"
fi
echo "records as: ${REEL:-not at all}"
P="${PARTS:-ways:0 early:9 escape:8}"; [ -n "${MEASURE:-}" ] || P="folders20:2 early:24 escape:8"
export BUDGET=$((1410 - SECONDS)); echo "$BUDGET s for the tests"
python3 -u $Z/main.py $P || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
