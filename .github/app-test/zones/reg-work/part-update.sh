# An update from a server on this Mac: one of another maker is refused, the real one goes in. It replaces the installed Perch, so it comes last.
section "an update: the copies and the server"
closewin; quit || force; NO0="$SUP/notes.json"; NOSUM=$(cksum < "$NO0" 2>/dev/null); CLIP0=$([ -s "$NO0" ] && [ -s "$SUP/Clips/index.json" ] && echo 1 || echo 0); R="$PWD"; WK="$HOME/work"; mkdir -p "$WK/www" "$WK/c"
{ PERCH_SIGN_DIR="$WK/c/one" src/Scripts/signing.sh; PERCH_SIGN_DIR="$WK/c/two" src/Scripts/signing.sh; } 2>&1 | tail -1
for d in one two; do security unlock-keychain -p "$(cat "$WK/c/$d/password")" "$WK/c/$d/signing.keychain-db"; done
security list-keychains -d user -s "$WK/c/one/signing.keychain-db" "$WK/c/two/signing.keychain-db" "$HOME/Library/Keychains/login.keychain-db"
# make NAME VERSION MAKER : a copy of the installed Perch with this version, signed as build.sh does
make() { local a="$WK/$1/Perch.app" id h p S; mkdir -p "$WK/$1"; ditto /Applications/Perch.app "$a"; plutil -replace CFBundleShortVersionString -string "$2" "$a/Contents/Info.plist"
  id=$(security find-identity -p codesigning "$WK/c/$3/signing.keychain-db" | awk '/Perch Local/{print $2; exit}'); S=(codesign --force --sign "$id" --keychain "$WK/c/$3/signing.keychain-db")
  for h in "$a"/Contents/Helpers/*.app; do for p in "$h"/Contents/MacOS/*; do [ "$(basename "$p")" = PerchWheel ] || "${S[@]}" "$p"; done; "${S[@]}" "$h"; done 2>/dev/null
  [ -f "$a/Contents/Helpers/PerchListen" ] && "${S[@]}" "$a/Contents/Helpers/PerchListen" 2>/dev/null
  for p in "$a"/Contents/PlugIns/*.appex; do "${S[@]}" --entitlements src/Resources/PerchFinder.entitlements "$p" 2>/dev/null; done
  "${S[@]}" "$a" 2>/dev/null; codesign --verify --deep --strict "$a" && echo "$1: $2 by $3"; }
M=$(make new 7.19.5 one; make other 7.19.5 two; make same 0.18.1 one); echo "$M"; READY=$(is "$(echo "$M" | grep -c ' by ')" 3)
for n in new other; do (cd "$WK/$n" && ditto -c -k --keepParent Perch.app Perch.zip); done; Q=$(stat -f %z "$WK/new/Perch.zip")
cd "$WK/c"; openssl req -x509 -newkey rsa:2048 -nodes -days 300 -keyout ca.key -out ca.pem -subj "/CN=App test" 2>/dev/null
printf 'subjectAltName=DNS:api.github.com\nextendedKeyUsage=serverAuth\n' > ext; openssl req -newkey rsa:2048 -nodes -keyout srv.key -out srv.csr -subj "/CN=api.github.com" 2>/dev/null; openssl x509 -req -in srv.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 300 -extfile ext -out srv.pem 2>/dev/null
sudo security authorizationdb write com.apple.trust-settings.admin allow 2>&1 | tail -1; guard 20 sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.pem 2>&1 | tail -1; cd "$R"; sudo cp /etc/hosts "$WK/hosts.was"
sudo sh -c 'echo "127.0.0.1 api.github.com" >> /etc/hosts; dscacheutil -flushcache; killall -HUP mDNSResponder'
: > "$OUT/server.txt"; sudo "$(command -v python3)" "$Z/stub.py" "$WK/www" "$WK/c/srv.pem" "$WK/c/srv.key" "$OUT/server.txt" > "$OUT/stub.log" 2>&1 & sleep 1.5
offer() { cp "$WK/$1/Perch.zip" "$WK/www/Perch.zip"; python3 -c "import json; json.dump({'tag_name': 'v7.19.5', 'draft': False, 'prerelease': False, 'html_url': 'https://github.com/', 'body': '## New\n- The dock opens up\n', 'assets': [{'name': 'Perch.zip', 'browser_download_url': 'https://api.github.com/Perch.zip', 'size': $(stat -f %z "$WK/$1/Perch.zip")}]}, open('$WK/www/latest.json', 'w'))"; }
offer other; LANE=$(guard 10 curl -s -m 8 --cacert "$WK/c/ca.pem" https://api.github.com/repos/x/releases/latest | grep -c 7.19.5); echo "the server answers here: $LANE"; asked() { grep -c "GET .*$1" "$OUT/server.txt"; }
say() { puppet ax $D 12 | grep -v AXMenu | awk '/"Perch Update"/{f=1} /"Perch Settings"/{f=0} f' | grep -E 'AXStaticText|AXButton desc' | sed -E 's/\[[0-9].*//; s/^ */    /' | cut -c1-190; }
sees() { say | grep -qF "$1"; }
btn() { puppet axpress "$1" --exact --role AXButton >/dev/null || echo "no button $1"; sleep "${2:-1.2}"; }
upshot() { shot "$1" $(puppet windows Perch | grep '"Perch Update"' | head -1 | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/'); }
ondisk() { defaults read /Applications/Perch.app/Contents/Info.plist CFBundleShortVersionString; }
whole() { codesign --verify --deep --strict /Applications/Perch.app; }
section "an update: another maker, then the real one"
[ -d "$WK/same/Perch.app" ] && { rm -rf /Applications/Perch.app; ditto "$WK/same/Perch.app" /Applications/Perch.app; }; defaults write $D updates.checkedAt -float "$(date +%s)"
READY=$(both $READY "$(is "$(ondisk)" 0.18.1)" "$LANE"); start; closewin; A0=$(asked latest); settings General; btn "Check Now" 2.5; puppet find "is available" >/dev/null 2>&1; sees "is available" || btn "Install 7.19.5…"; upshot update-offer
judge "a new release is offered" $READY "$([ "$(asked latest)" -gt "$A0" ] && echo 1 || echo 0)" "$(both "$(yes_ sees "7.19.5 is available")" "$(yes_ sees "Install and Relaunch")")" "$(say | tr -s ' \n' ' ' | cut -c1-240)"
Z0=$(asked Perch.zip); O=$(yes_ sees "7.19.5 is available"); btn "Install and Relaunch" 0.3; upto 60 sees "was not installed"; upshot update-other
judge "a copy signed by another maker is refused, and Perch says why" "$(both $READY $O)" "$([ "$(asked Perch.zip)" -gt "$Z0" ] && echo 1 || echo 0)" "$(both "$(yes_ sees "not signed by the maker")" "$(is "$(ondisk)" 0.18.1)" "$(yes_ alive)")" "$(say | tr -s ' \n' ' ' | cut -c1-240) on disk $(ondisk)"
F=$(yes_ sees "was not installed"); btn Close; X=$(baricon); puppet rclick ${X:-1700} 12; sleep 1; shot update-menu; G=$(nt menu "Install Perch 7.19.5"); echo "  $G"; sleep 1.5
judge "the menu of the icon offers it again, not the old failure" "$(both $F "$(some "$X")")" "$(has "$G" "menu Install Perch")" "$(both "$(yes_ sees "7.19.5 is available")" "$(yes_ sees "Install and Relaunch")")" "$(say | tr -s ' \n' ' ' | cut -c1-240)"
sees "Install and Relaunch" || { puppet key esc; settings General; btn "Install 7.19.5…" 1.5; }
btn "Install and Relaunch" 0.3; upto 60 sees "was not installed"; F=$(yes_ sees "was not installed"); offer new; BEFORE=$(pid); Z0=$(asked Perch.zip); btn "Try Again" 0.2
newcopy() { [ -n "$(pid)" ] && [ "$(pid)" != "$BEFORE" ]; }; upto 80 newcopy; sleep 6; shot update-after
judge "Try Again loads it anew, the update goes in and Perch runs again" "$(both $READY $F "$(some "$BEFORE")")" "$([ "$(asked Perch.zip)" -gt "$Z0" ] && echo 1 || echo 0)" "$(both "$(yes_ newcopy)" "$(is "$(ondisk)" 7.19.5)" "$(yes_ whole)" "$(yes_ alive)")" "$BEFORE is now $(pid), on disk $(ondisk)"
judge "the notes and the clipboard history are still there afterwards" $CLIP0 "$(is "$(ondisk)" 7.19.5)" "$(both "$(is "$(cksum < "$NO0")" "$NOSUM")" "$(yes_ test -s "$SUP/Clips/index.json")")" ""
closewin; quit; sudo pkill -f "$Z/stub.py"; sudo cp "$WK/hosts.was" /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; rm -rf "$WK/new" "$WK/other" "$WK/same" "$WK/www"; security default-keychain >/dev/null
