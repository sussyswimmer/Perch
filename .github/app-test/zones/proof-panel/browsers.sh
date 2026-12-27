section "5b downloads by real browsers"
closewin; quit; defaults write $D notch.noticeDownloads -bool true; start; closewin; back; away; rm -f ~/Downloads/*
# The two browsers of this Mac as a person has them: opened before, and allowed to write into Downloads.
for a in "Google Chrome" Firefox; do sudo xattr -dr com.apple.quarantine "/Applications/$a.app" 2>/dev/null; done
for b in com.google.Chrome org.mozilla.firefox; do sudo sqlite3 "$USR" "INSERT OR REPLACE INTO access ($C) VALUES('kTCCServiceSystemPolicyDownloadsFolder','$b',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; done; killall tccd; sudo killall tccd
python3 $Z/slow.py 8932 > /tmp/slow.log 2>&1 & SLOW=$!
U=http://127.0.0.1:8932; sleep 1
# by NAME APP SECONDS arguments : nothing in here can wait longer than its limit
by() { local n="$1" app="$2" s="$3" c p; shift 3; echo "--- $n $(date +%T)"; [ -d "/Applications/$app.app" ] || { note "no $app here"; return; }
  guard $((s+20)) nt texts "$s" > "/tmp/seen-$n.txt" & p=$!; ( guard 40 open -na "$app" --args "$@" || echo "open took too long" ) & for i in $(seq 1 24); do AXAPP=CoreServicesUIAgent guard 5 puppet clickon Open --role AXButton --exact >/dev/null 2>&1 && { echo "macOS asked whether to open it: Open"; break; }; pgrep -x "$app" >/dev/null && [ $i -gt 8 ] && break; sleep 1; done; wait $p; echo "looked, $(date +%T)"; cat "/tmp/seen-$n.txt"; c=$(grep -c "by-$n" "/tmp/seen-$n.txt"); is "$n: notices of the file" "$c" 1
  ls -la ~/Downloads | tail -n +4; shot "$n"; guard 6 puppet windows Perch | head -3 || { fail "Perch does not answer"; guard 20 sample Perch 3 -file "$OUT/sample-$n.txt" >/dev/null 2>&1; }
  pkill -x "$app"; pkill -x firefox; sleep 1; }
by Chrome "Google Chrome" 45 --no-first-run --no-default-browser-check --use-mock-keychain --user-data-dir=/tmp/chrome-test "$U/by-Chrome.zip?size=2500000&secs=5"
by Firefox Firefox 45 "$U/by-Firefox.zip?size=2500000&secs=5"
cat /tmp/slow.log | tail -8; kill $SLOW 2>/dev/null; closewin; quit; defaults write $D notch.noticeDownloads -bool false; start; closewin; textedit
