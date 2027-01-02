# Temporary: read by app.sh. The extension that puts New File into Finder's menus.
section "the Finder extension"
X="$APP/Contents/PlugIns/PerchFinder.appex"; B="$X/Contents/MacOS/PerchFinder"; I=dev.perch.Perch.FinderSync
otool -L "$B" | grep FinderSync; otool -l "$B" | grep -A3 LC_BUILD_VERSION | grep minos
nm -u "$B" | grep -cE '_NSExtensionMain|FIFinderSync$' | grep -qx 2 && pass "the extension is bound to FinderSync" || { fail "the extension is bound to FinderSync"; nm -u "$B" | grep -iE 'extension|finder'; }
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tail -4; check "the signature of the app with what is in it holds" codesign --verify --deep --strict "$APP"
[ "$(codesign -d --entitlements - "$X" 2>/dev/null | grep -c app-sandbox)" -gt 0 ] && pass "the extension is in a sandbox" || fail "the extension is in a sandbox"
pgrep -x Perch >/dev/null || start "runs for the extension"
pluginkit -a "$X"; sleep 1; pluginkit -e use -i $I; sleep 2; pluginkit -m -v -i $I
[ "$(pluginkit -m -i $I | grep -c '^+')" -gt 0 ] && pass "macOS knows the extension" || { fail "macOS knows the extension"; log show --last 2m --predicate 'process == "pkd"' | grep -i perch | tail -10 | cut -c1-240; }
killall Finder; sleep 3; mkdir -p "$HOME/probe/folder"; open "$HOME/probe/folder"; sleep 6
one=$(pgrep -x PerchFinder | head -1); sleep 10; two=$(pgrep -x PerchFinder | head -1); echo "extension: ${one:-none}, later ${two:-none}"
[ -n "$one" ] && [ "$one" = "$two" ] && pass "Finder starts the extension and it stays" || { fail "Finder starts the extension and it stays"; log show --last 1m --predicate 'process == "PerchFinder"' | tail -20 | cut -c1-240; }
ls "$HOME/Library/Logs/DiagnosticReports" 2>/dev/null | grep PerchFinder && fail "the extension does not crash" || pass "the extension does not crash"
# A right click on the empty part of the folder's window.
read -r WX WY WW WH <<<"$(puppet windows Finder | grep 'layer 0 ' | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/')"
# Finder does not list a menu of a right click among its parts, so the places around the click are asked.
RX=$((${WX:-0}+${WW:-0}*2/3)); RY=$((${WY:-0}+${WH:-0}*2/3))
new_file() { local y; for y in $(seq $((RY-330)) 11 $((RY+420))); do [ "$y" -gt 30 ] && puppet at $((RX+40)) "$y"; done 2>/dev/null | grep '"New File"' | head -1; }
if [ -n "${WX:-}" ]; then
  puppet rclick $RX $RY; sleep 2; shot finder-menu; N=$(new_file); echo "line: ${N:-none}"
  [ -n "$N" ] && pass "Finder's menu has New File" || { fail "Finder's menu has New File"; for y in 6 30 60 120; do puppet at $((RX+40)) $((RY+y)); done | cut -c1-160; }
  if [ -n "$N" ]; then read -r NX NY NW _ <<<"$(sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' <<<"$N")"; puppet move $((NX+30)) $((NY+10)); sleep 1.5; shot finder-kinds
    K=$(for x in $((NX+NW+40)) $((NX-60)); do puppet at $x $((NY+10)); done | grep -m1 AXMenuItem); echo "first kind: ${K:-none}"; [ -n "$K" ] && pass "New File opens its kinds" || fail "New File opens its kinds"; fi
  puppet key esc esc; sleep 0.5; stop; sleep 1
  puppet rclick $RX $RY; sleep 2; shot finder-menu-without; M=$(puppet at $((RX+40)) $((RY+10)) | cut -c1-160); echo "the menu then: ${M:-none}"; [ "$(grep -c AXMenuItem <<<"$M")" -gt 0 ] && [ -z "$(new_file)" ] && pass "no New File while Perch is closed" || fail "no New File while Perch is closed"; puppet key esc
else fail "a window of Finder"; puppet windows Finder; fi
pluginkit -e ignore -i $I; pluginkit -r "$X"; killall Finder; sleep 2
pgrep -x Perch >/dev/null && { stop || fail "quits after the extension"; }
