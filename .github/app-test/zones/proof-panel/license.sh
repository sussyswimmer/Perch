section "10 the license window and the date"
# A copy that knows only the license made here, for this Mac, and that looks every 4 seconds instead of every hour. It stays on this Mac.
closewin; quit; LB="$HOME/seat"
if until_ 420 test -f /tmp/seat-built && [ -d "$LB/build/Perch.app" ]; then
  sudo sh -c 'echo "127.0.0.1 www.maxwellolander.site" >> /etc/hosts; dscacheutil -flushcache; killall -HUP mDNSResponder'
  mkdir -p "$HOME/work"; mv /Applications/Perch.app "$HOME/work/rig.app"; ditto "$LB/build/Perch.app" /Applications/Perch.app; defaults delete $D license.locked 2>/dev/null; seat write "$LB" "$SUP/license.json"
  gate() { puppet windows Perch | grep -q '"Perch License"'; }; dock() { puppet windows Perch | grep -q 'layer 20 '; }; open_() { dock && ! gate; }
  words() { puppet ax $D 10 | grep -E 'AXStaticText|AXTextField' | sed -E 's/\[[0-9].*//; s/^ */    /' | cut -c1-200; }
  sudo systemsetup -setusingnetworktime off >/dev/null 2>&1; start; sleep 5; open_ && pass "it runs on its license" || { fail "it does not run on its license"; words; }; closewin; REAL=$(date +%s)
  for days in 40 -3; do
    A=$(date +%s); sudo date $(date -r $((A + days * 86400)) +%m%d%H%M%Y.%S) >/dev/null; echo "--- the date is $(date '+%F'), $days days off"
    until_ 40 gate && pass "Perch goes to the license window" || fail "no license window"; sleep 1; shot "license-$days"; words; puppet find "date on this Mac is wrong" >/dev/null && pass "it speaks of the date" || fail "not a word about the date"; dock && fail "the dock is there too" || pass "the dock is away"
    sudo date $(date -r $(( $(date +%s) - days * 86400 )) +%m%d%H%M%Y.%S) >/dev/null; date '+%F'; until_ 20 open_ && pass "with the right date Perch opens by itself" || fail "it stays shut"; sleep 5; open_ && pass "and it stays open" || fail "it shut again"; shot "license-$days-right"; closewin; defaults read $D license.locked 2>/dev/null
  done
  echo "--- a copied mail"; quit; mv "$SUP/license.json" /tmp/license.json; open -a /Applications/Perch.app; until_ 15 gate || fail "no license window"; sleep 1
  printf 'Hello,\n\nthank you for buying Perch. Your key:\nPERCH-AB12C-DE34F-GH56J-KL78M\n\nPut it into the window that comes up.\n' | pbcopy; puppet clickon Paste --role AXButton --exact >/dev/null; sleep 0.6; is "the field after Paste" "$(puppet value 'License key' --role AXTextField)" "PERCH-AB12C-DE34F-GH56J-KL78M"; shot license-paste
  C Activate AXButton 2.5; words; shot license-offline; puppet key cmd+w; sleep 1.5; alive && fail "cmd+W leaves it open" || pass "closing the window ends Perch"; force 2>/dev/null
  sudo systemsetup -setusingnetworktime on >/dev/null 2>&1
else fail "no copy for this test"; tail -5 /tmp/seat-build.txt; fi
