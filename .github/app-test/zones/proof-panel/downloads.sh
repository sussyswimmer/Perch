section "5 downloads and the click on their notice"
closewin; quit; defaults write $D notch.noticeDownloads -bool true; start; closewin; back; os -e 'tell application "Finder" to close every window'; rm -f ~/Downloads/*
python3 $Z/slow.py 8932 > /tmp/slow.log 2>&1 & SLOW=$!
U=http://127.0.0.1:8932; sleep 1
# seen NAME SECONDS WANTED command : what the notch says while the command runs
seen() { local n="$1" s="$2" w="$3" c; shift 3; echo "--- $n"; nt texts "$s" > "/tmp/seen-$n.txt" & local p=$!; sleep 0.4; "$@"; wait $p; cat "/tmp/seen-$n.txt"; c=$(grep -c "Downloads" "/tmp/seen-$n.txt"); is "$n: notices" "$c" "$w"; }
seen curl 15 1 sh -c "cd ~/Downloads && curl -sO '$U/curl.zip?size=3000000&secs=6'; date +%T"
seen curl-o 16 1 sh -c "cd ~/Downloads && curl -s -o slow.zip '$U/slow.zip?size=3000000&secs=5&stall=2'; date +%T"
seen firefox-way 10 1 sh -c 'cd ~/Downloads; : > fox.dmg; : > fox.dmg.part; for i in 1 2 3 4 5; do head -c 200000 /dev/urandom >> fox.dmg.part; sleep 0.8; done; mv fox.dmg.part fox.dmg; date +%T'
seen chrome-way 9 1 sh -c 'cd ~/Downloads; for i in 1 2 3 4; do head -c 200000 /dev/urandom >> "Unconfirmed 12.crdownload"; sleep 0.8; done; mv "Unconfirmed 12.crdownload" chrome.zip; date +%T'
echo "--- the click"
away; head -c 700000 /dev/urandom > /tmp/click.zip; mv /tmp/click.zip ~/Downloads/click-me.zip; until_ 8 puppet find "click-me.zip" || fail "no notice"; puppet move 960 40; sleep 1; panel notice-under-pointer; yes_ "the panel stays shut under the pointer" closed; puppet find "click-me.zip" | head -2
puppet click 960 40; sleep 1.2; panel notice-clicked; is "in front after the click" "$(puppet front)" Finder; is "Finder shows" "$(os -e 'tell application "Finder" to get name of item 1 of (get selection as alias list)' | xargs)" "click-me.zip"; yes_ "the panel is shut after the click" closed; sleep 1.2; yes_ "and a while later, the pointer still there" closed; shot notice-finder; away; hoverpill; yes_ "it opens again after leaving" isopen; away
echo "--- real browsers"
os -e 'tell application "Finder" to close every window'; ls /Applications | grep -i "chrome.app\|firefox"
seen Chrome 22 1 open -na "Google Chrome" --args --no-first-run --no-default-browser-check "$U/by-chrome.zip?size=2500000&secs=5"; shot chrome; ls -la ~/Downloads; osascript -e 'tell application "Google Chrome" to quit' >/dev/null 2>&1
[ -d /Applications/Firefox.app ] && { seen Firefox 24 1 open -na Firefox --args "$U/by-firefox.zip?size=2500000&secs=5"; shot firefox; ls -la ~/Downloads; osascript -e 'tell application "Firefox" to quit' >/dev/null 2>&1; }
cat /tmp/slow.log; kill $SLOW 2>/dev/null; quit; defaults write $D notch.noticeDownloads -bool false; start; closewin; textedit
