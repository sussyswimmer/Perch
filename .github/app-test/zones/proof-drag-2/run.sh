# app: 6c6f3189772985947d6eb3c5d13a8c3b56f74024
# os: macos-26
# minutes: 25
Z=.github/app-test/zones/proof-drag-2; export PYTHONDONTWRITEBYTECODE=1 LC_ALL=en_US.UTF-8
export ROLE=old; grep -q "enum LeavingFile" src/Sources/Perch/Support.swift && ROLE=new; echo "the $ROLE build"
[ $ROLE = new ] && ( guard 280 "$P" --calc-check --all > "$OUT/calc-check.txt" 2>&1; echo "exit $?" >> "$OUT/calc-check.txt" ) &
CALC=$!
for t in tk wins; do swiftc -O $Z/$t.swift -o bin/$t 2>&1 | grep -A6 error:; done
swiftc -O $Z/look/main.swift src/Sources/Perch/CalendarIcon.swift -o bin/iconlook 2>&1 | grep -A6 error:
for f in "-D TRANSFER -D CONFIG" "-D TRANSFER" ""; do [ -x bin/bench ] || { swiftc -Onone $f $Z/bench/main.swift $Z/bench/bench.swift -o bin/bench > "$OUT/bench-build.txt" 2>&1; [ -x bin/bench ] && echo "bench with [$f]" || grep -A6 error: "$OUT/bench-build.txt" | head -20; }; done
ls bin; for t in tk wins iconlook bench vdisplay; do [ -x bin/$t ] || fail "$t did not compile"; done
[ $ROLE = new ] && { section "the checks of the calculator"; wait $CALC; tail -3 "$OUT/calc-check.txt"; grep "FAIL" "$OUT/calc-check.txt" | head -30; }
TCC="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
C="service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified"
{ sudo sqlite3 "$TCC" "select distinct client||'|'||client_type from access"; sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "select distinct client||'|'||client_type from access"; echo "/usr/bin/osascript|1"; } 2>/dev/null | sort -u | while IFS='|' read -r who kind; do
  case "$who" in dev.perch*) continue ;; esac
  for b in com.apple.TextEdit com.apple.finder com.apple.Terminal com.apple.systemevents com.apple.Safari; do sudo sqlite3 "$TCC" "INSERT OR REPLACE INTO access ($C) VALUES('kTCCServiceAppleEvents','$who',$kind,2,3,1,NULL,NULL,0,'$b',NULL,0,$(date +%s));" 2>/dev/null; done
done
killall tccd 2>/dev/null; sudo killall tccd 2>/dev/null
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false; defaults write com.apple.finder WarnOnEmptyTrash -bool false; defaults write com.apple.TextEdit NSQuitAlwaysKeepsWindows -bool false; killall Finder; sleep 2
defaults write com.apple.dock autohide -bool true; killall Dock; sleep 1
sudo xattr -dr com.apple.quarantine "/Applications/Google Chrome.app" 2>/dev/null
export BUDGET=$((1430 - SECONDS)); echo "$BUDGET s for the tests"
python3 -u $Z/attack.py || FAILS=$((FAILS+1))
section "end"; crashes; head -30 "$OUT/perch-err.log"
