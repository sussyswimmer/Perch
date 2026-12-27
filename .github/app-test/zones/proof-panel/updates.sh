section "9 an update that fails, and one that works"
closewin; quit; R="$PWD"; WK="$HOME/work"; mkdir -p "$WK/www" "$WK/c"
{ PERCH_SIGN_DIR="$WK/c/one" src/Scripts/signing.sh; PERCH_SIGN_DIR="$WK/c/two" src/Scripts/signing.sh; } 2>&1 | tail -2
for d in one two; do security unlock-keychain -p "$(cat "$WK/c/$d/password")" "$WK/c/$d/signing.keychain-db"; done
security list-keychains -d user -s "$WK/c/one/signing.keychain-db" "$WK/c/two/signing.keychain-db" "$HOME/Library/Keychains/login.keychain-db"
# make NAME VERSION MAKER: a copy of the installed Perch with this version, signed the way build.sh does
make() { local a="$WK/$1/Perch.app" id h p; mkdir -p "$WK/$1"; ditto /Applications/Perch.app "$a"; plutil -replace CFBundleShortVersionString -string "$2" "$a/Contents/Info.plist"
  id=$(security find-identity -p codesigning "$WK/c/$3/signing.keychain-db" | awk '/Perch Local/{print $2; exit}'); S=(codesign --force --sign "$id" --keychain "$WK/c/$3/signing.keychain-db")
  for h in "$a"/Contents/Helpers/*.app; do for p in "$h"/Contents/MacOS/*; do [ "$(basename "$p")" = PerchWheel ] || "${S[@]}" "$p"; done; "${S[@]}" "$h"; done 2>/dev/null
  [ -f "$a/Contents/Helpers/PerchListen" ] && "${S[@]}" "$a/Contents/Helpers/PerchListen" 2>/dev/null
  for p in "$a"/Contents/PlugIns/*.appex; do "${S[@]}" --entitlements src/Resources/PerchFinder.entitlements "$p" 2>/dev/null; done
  "${S[@]}" "$a" 2>/dev/null; codesign --verify --deep --strict "$a" && echo "$1: $2 by $3"; }
make new 0.19.5 one; make other 0.19.5 two; make same 0.18.1 one; mkdir -p "$WK/half"
for n in new other; do (cd "$WK/$n" && ditto -c -k --keepParent Perch.app Perch.zip); done; Q=$(stat -f %z "$WK/new/Perch.zip"); head -c $((Q/2)) "$WK/new/Perch.zip" > "$WK/half/Perch.zip"
cd "$WK/c"; openssl req -x509 -newkey rsa:2048 -nodes -days 300 -keyout ca.key -out ca.pem -subj "/CN=App test" 2>/dev/null
printf 'subjectAltName=DNS:api.github.com\nextendedKeyUsage=serverAuth\n' > ext; openssl req -newkey rsa:2048 -nodes -keyout srv.key -out srv.csr -subj "/CN=api.github.com" 2>/dev/null; openssl x509 -req -in srv.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 300 -extfile ext -out srv.pem 2>/dev/null
sudo security authorizationdb write com.apple.trust-settings.admin allow 2>&1 | tail -1; sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.pem 2>&1 | tail -1; cd "$R"; sudo cp /etc/hosts "$WK/hosts.was"
sudo sh -c 'echo "127.0.0.1 api.github.com" >> /etc/hosts; dscacheutil -flushcache; killall -HUP mDNSResponder'
sudo python3 $Z/stub.py "$WK/www" "$WK/c/srv.pem" "$WK/c/srv.key" "$OUT/server.txt" > /tmp/stub.log 2>&1 & sleep 1.5
offer() { cp "$WK/$1/Perch.zip" "$WK/www/Perch.zip"; python3 -c "import json; json.dump({'tag_name': 'v0.19.5', 'draft': False, 'prerelease': False, 'html_url': 'https://github.com/sussyswimmer/Perch/releases', 'body': '## New\n- The dock opens up\n', 'assets': [{'name': 'Perch.zip', 'browser_download_url': 'https://api.github.com/Perch.zip', 'size': $(stat -f %z "$WK/$1/Perch.zip")}]}, open('$WK/www/latest.json', 'w'))"; }
say() { puppet ax $D 12 | grep -v AXMenu | awk '/"Perch Update"/{f=1} /"Perch Settings"/{f=0} f' | grep -E 'AXStaticText|AXButton desc' | sed -E 's/\[[0-9].*//; s/^ */    /' | cut -c1-190; }
sees() { say | grep -qF "$1"; }
btn() { puppet axpress "$1" --exact --role AXButton >/dev/null || echo "no button $1"; sleep "${2:-1.2}"; }
upshot() { shot "$1" $(puppet windows Perch | grep '"Perch Update"' | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'); }
rm -rf /Applications/Perch.app; ditto "$WK/same/Perch.app" /Applications/Perch.app; offer half; defaults write $D updates.checkedAt -float "$(date +%s)"
start; closewin; settings General; btn "Check Now" 2.5; sees "is available" || btn "Install 0.19.5…"; sees "0.19.5 is available" && pass "the release is on offer" || { fail "no offer"; say; }
btn "Install and Relaunch" 0.5; until_ 40 sees "was not installed"; upshot update-damaged; say; sees "The download is damaged or not complete." && pass "a damaged download says so" || fail "other words for a damaged download"; sees "Try Again" && pass "Try Again is there" || fail "no Try Again"
offer other; btn "Try Again" 0.5; until_ 5 sees "Downloading" && pass "Try Again loads it again" || note "no download seen"; until_ 40 sees "not signed by the maker" && pass "another maker's copy is refused" || { fail "another maker"; say; }; echo "   on disk: $(defaults read /Applications/Perch.app/Contents/Info.plist CFBundleShortVersionString)"
btn Close; btn "Install 0.19.5…" 1.5; upshot update-again; sees "0.19.5 is available" && sees "Install and Relaunch" && pass "Install in Settings offers the release again, not the old failure" || { fail "Install in Settings"; say; }; btn Later
puppet click $(puppet windows Perch | grep 'layer 25' | head -1 | sed -E 's/.*\[([0-9]+),([0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \3/' | awk '{print int($1 + $2 / 2), 12}'); sleep 1; shot update-menu; puppet find "Install Perch 0.19.5" | head -2; puppet key esc; sleep 0.4
offer new; closewin; settings General; btn "Install 0.19.5…" 1.5; BEFORE=$(pid); btn "Install and Relaunch" 0.5; newcopy() { [ -n "$(pid)" ] && [ "$(pid)" != "$BEFORE" ]; }; until_ 60 newcopy && pass "the update went in: $BEFORE is now $(pid)" || { fail "no new copy"; say; }
sleep 6; is "version on disk" "$(defaults read /Applications/Perch.app/Contents/Info.plist CFBundleShortVersionString)" 0.19.5; shot update-after; alive && pass "the new copy runs" || fail "the new copy does not run"; closewin; quit
sudo pkill -f proof-panel/stub.py; sudo cp "$WK/hosts.was" /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
