# Temporary: read by app.sh. The extension that puts New File into Finder's menus.
section "the Finder extension"
X="$APP/Contents/PlugIns/PerchFinder.appex"; B="$X/Contents/MacOS/PerchFinder"; I=dev.perch.Perch.FinderSync
otool -L "$B" | grep FinderSync; otool -l "$B" | grep -A3 LC_BUILD_VERSION | grep minos
nm -u "$B" | grep -cE '_NSExtensionMain|FIFinderSync$' | grep -qx 2 && pass "the extension is bound to FinderSync" || { fail "the extension is bound to FinderSync"; nm -u "$B" | grep -iE 'extension|finder'; }
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tail -4; check "the signature of the app with what is in it holds" codesign --verify --deep --strict "$APP"
codesign -d --entitlements - "$X" 2>/dev/null | grep -q app-sandbox && pass "the extension is in a sandbox" || fail "the extension is in a sandbox"
pgrep -x Perch >/dev/null || start "runs for the extension"
pluginkit -a "$X"; sleep 1; pluginkit -e use -i $I; sleep 2; pluginkit -m -v -i $I
pluginkit -m -i $I | grep -q '^+' && pass "macOS knows the extension" || { fail "macOS knows the extension"; log show --last 2m --predicate 'process == "pkd"' | grep -i perch | tail -10 | cut -c1-240; }
killall Finder; sleep 3; mkdir -p "$HOME/probe/folder"; open "$HOME/probe/folder"; sleep 6
one=$(pgrep -x PerchFinder | head -1); sleep 10; two=$(pgrep -x PerchFinder | head -1); echo "extension: ${one:-none}, later ${two:-none}"
[ -n "$one" ] && [ "$one" = "$two" ] && pass "Finder starts the extension and it stays" || { fail "Finder starts the extension and it stays"; log show --last 1m --predicate 'process == "PerchFinder"' | tail -20 | cut -c1-240; }
ls "$HOME/Library/Logs/DiagnosticReports" 2>/dev/null | grep PerchFinder && fail "the extension does not crash" || pass "the extension does not crash"
# A right click on the empty part of the folder's window.
read -r WX WY WW WH <<<"$(puppet windows Finder | grep 'layer 0 ' | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"
new_file() { AXAPP=com.apple.finder puppet find "New File" --role AXMenuItem --exact 2>/dev/null | head -1; }
if [ -n "${WX:-}" ]; then
  puppet rclick $((WX+WW*2/3)) $((WY+WH*2/3)); sleep 2; shot finder-menu; N=$(new_file); echo "line: ${N:-none}"
  [ -n "$N" ] && pass "Finder's menu has New File" || { fail "Finder's menu has New File"; AXAPP=com.apple.finder puppet find "" --role AXMenuItem | head -20 | cut -c1-120; }
  if [ -n "$N" ]; then read -r NX NY <<<"$(sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2/' <<<"$N")"; puppet move $((NX+30)) $((NY+10)); sleep 1.5; shot finder-kinds; fi
  puppet key esc esc; sleep 0.5; stop; sleep 1
  puppet rclick $((WX+WW*2/3)) $((WY+WH*2/3)); sleep 2; shot finder-menu-without; [ -z "$(new_file)" ] && pass "no New File while Perch is closed" || fail "no New File while Perch is closed"; puppet key esc
else fail "a window of Finder"; puppet windows Finder; fi
pluginkit -e ignore -i $I; pluginkit -r "$X"; killall Finder; sleep 2
pgrep -x Perch >/dev/null && { stop || fail "quits after the extension"; }
