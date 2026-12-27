# app: 0.19.0
# os: macos-26
# minutes: 25
. .github/app-test/zones/dock/d.sh
. $Z/part-life.sh
. $Z/part-layout.sh
. $Z/part-mcp.sh
. $Z/part-restart.sh
section "checks that Perch brings along"
quit; mkdir -p /tmp/ic /tmp/if; guard 90 "$P" --layout-check 2>&1 | grep -v "^PASS" | tail -20; guard 200 "$P" --icon-film-check /tmp/if 2>&1 | grep -v "^PASS" | tail -20; guard 90 "$P" --icons-test /tmp/ic 2>&1 | tail -5; cp /tmp/ic/*.png "$OUT/" 2>/dev/null
section "end"
crashes; head -40 "$OUT/perch-err.log"; echo "FAILS $FAILS"
