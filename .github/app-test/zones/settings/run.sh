# app: 0.19.0
# os: macos-26
# minutes: 40
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }
R="$PWD"; W="$HOME/work"; mkdir -p "$W/rel" "$W/www" "$W/c"
curl -sSfL -o "$W/rel/18.zip" https://github.com/sussyswimmer/Perch/releases/download/v0.18.1/Perch.zip
curl -sSfL -o "$W/rel/17.zip" https://github.com/sussyswimmer/Perch/releases/download/v0.17.0/Perch.zip
for v in 17 18; do mkdir -p "$W/rel/$v"; ditto -xk "$W/rel/$v.zip" "$W/rel/$v"; done
section "who signed what"
for a in "$W/rel/17/Perch.app" "$W/rel/18/Perch.app" /Applications/Perch.app; do echo "$a $(defaults read "$a/Contents/Info.plist" CFBundleShortVersionString)"; codesign -d -r- "$a" 2>&1 | tail -1; codesign -dvv "$a" 2>&1 | grep -E "Authority|Signature|TeamId|flags"; codesign --verify --deep --strict "$a" 2>&1 | tail -2; spctl -a -vv "$a" 2>&1 | head -3; done
zipinfo -1 "$W/rel/18.zip" | grep -v '^Perch.app/' | head -5; zipinfo -1 "$W/rel/18.zip" | wc -l
echo "own check of the installed copy:"; guard 40 "$P" --update-check; guard 40 "$P" --update-verify "$W/rel/18/Perch.app"
section "two makers"
PERCH_SIGN_DIR="$W/c/one" src/Scripts/signing.sh; PERCH_SIGN_DIR="$W/c/two" src/Scripts/signing.sh
for d in one two; do security unlock-keychain -p "$(cat "$W/c/$d/password")" "$W/c/$d/signing.keychain-db"; done
security list-keychains -d user -s "$W/c/one/signing.keychain-db" "$W/c/two/signing.keychain-db" "$HOME/Library/Keychains/login.keychain-db"
# make NAME VERSION KEYS: a copy of the installed Perch with this version, signed the way build.sh does
make() { local a="$W/$1/Perch.app"; mkdir -p "$W/$1"; ditto /Applications/Perch.app "$a"; plutil -replace CFBundleShortVersionString -string "$2" "$a/Contents/Info.plist"
  local id; if [ "$3" = none ]; then S=(codesign --force --sign -); else id=$(security find-identity -p codesigning "$W/c/$3/signing.keychain-db" | awk '/Perch Local/{print $2; exit}'); S=(codesign --force --sign "$id" --keychain "$W/c/$3/signing.keychain-db"); fi
  local h p; for h in "$a"/Contents/Helpers/*.app; do for p in "$h"/Contents/MacOS/*; do [ "$(basename "$p")" = PerchWheel ] || "${S[@]}" "$p"; done; "${S[@]}" "$h"; done 2>/dev/null
  [ -f "$a/Contents/Helpers/PerchListen" ] && "${S[@]}" "$a/Contents/Helpers/PerchListen" 2>/dev/null
  for p in "$a"/Contents/PlugIns/*.appex; do "${S[@]}" --entitlements src/Resources/PerchFinder.entitlements "$p" 2>/dev/null; done
  "${S[@]}" "$a" 2>/dev/null; codesign --verify --deep --strict "$a" && echo "$1: $2 by $3: $(codesign -d -r- "$a" 2>/dev/null | tail -1 | cut -c1-150)"; }
make old 0.18.1 one; make new 0.19.0 one; make other 0.19.0 two; make bare 0.19.0 none; make older 0.18.0 one; make same 0.18.1 one
for n in new other bare older same; do (cd "$W/$n" && ditto -c -k --keepParent Perch.app Perch.zip); done
mkdir -p "$W/cut" "$W/extra" "$W/bits" "$W/not"; head -c 20000000 "$W/new/Perch.zip" > "$W/cut/Perch.zip"
cp "$W/new/Perch.zip" "$W/extra/Perch.zip"; (cd "$W/extra" && echo hello > note.txt && zip -q Perch.zip note.txt)
cp "$W/new/Perch.zip" "$W/bits/Perch.zip"; printf 'XXXXXXXX' | dd of="$W/bits/Perch.zip" bs=1 seek=15000000 conv=notrunc 2>/dev/null
echo '<html>404</html>' > "$W/not/Perch.zip"
release() { python3 - "$1" "$2" "$3" "${4:-}" <<'P'
import json,sys,os
tag,link,out,size=sys.argv[1:5]
json.dump({"tag_name":tag,"draft":False,"prerelease":False,"html_url":"https://github.com/sussyswimmer/Perch/releases","body":"## New\n- The dock opens up\n- **Faster** notch panel\n\n## Fixed\n- A long line that says what was fixed, in enough words that it has to wrap at the edge of the window and go on\n"*3,
 "assets":[{"name":"Perch.zip","browser_download_url":link,"size":int(size or 0)}]},open(out,'w'))
P
}
section "installs by the hidden check"
for n in cut extra bits not other bare older same new; do
  release v0.19.0 "file://$W/$n/Perch.zip" "$W/$n.json" "$(stat -f %z "$W/$n/Perch.zip")"
  echo "[$n] $(guard 120 "$W/old/Perch.app/Contents/MacOS/Perch" --update-test "$W/$n.json" 2>&1 | tail -1) | on disk: $(defaults read "$W/old/Perch.app/Contents/Info.plist" CFBundleShortVersionString) $(codesign --verify --deep --strict "$W/old/Perch.app" 2>&1 | tail -1)"
done
echo "again from 0.19.0: $(guard 90 "$W/old/Perch.app/Contents/MacOS/Perch" --update-test "$W/new.json" 2>&1 | tail -1)"
echo "from a folder without the right to write:"; mkdir -p "$W/ro"; ditto "$W/same/Perch.app" "$W/ro/Perch.app"; chmod 555 "$W/ro"; guard 60 "$W/ro/Perch.app/Contents/MacOS/Perch" --update-test "$W/new.json" 2>&1 | tail -1; chmod 755 "$W/ro"
echo "0.17.0 takes 0.18.1:"; guard 60 codesign --verify -R="$(codesign -d -r- "$W/rel/17/Perch.app" 2>/dev/null | sed -n 's/^designated => //p')" "$W/rel/18/Perch.app" && echo "yes, the same maker"
section "a server on this Mac"
cd "$W/c"; openssl req -x509 -newkey rsa:2048 -nodes -days 300 -keyout ca.key -out ca.pem -subj "/CN=App test" 2>/dev/null
printf 'subjectAltName=DNS:api.github.com,DNS:www.maxwellolander.site\nextendedKeyUsage=serverAuth\n' > ext
openssl req -newkey rsa:2048 -nodes -keyout srv.key -out srv.csr -subj "/CN=api.github.com" 2>/dev/null; openssl x509 -req -in srv.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 300 -extfile ext -out srv.pem 2>/dev/null
sudo security authorizationdb write com.apple.trust-settings.admin allow 2>&1 | tail -1
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain ca.pem 2>&1 | tail -1
cd "$R"; sudo cp /etc/hosts "$W/hosts.was"
hosts() { sudo cp "$W/hosts.was" /etc/hosts; local h; for h in "$@"; do echo "127.0.0.1 $h" | sudo tee -a /etc/hosts >/dev/null; done; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; sleep 1; }
serve() { sudo python3 $Z/stub.py "$W/www" "$W/c/srv.pem" "$W/c/srv.key" "$OUT/server.txt" >> "$OUT/stub.log" 2>&1 & sleep 1.5; }
unserve() { sudo pkill -f settings/stub.py; sleep 0.5; }
trap 'sudo cp "$W/hosts.was" /etc/hosts' EXIT
hosts api.github.com
echo "nothing answers: $(guard 40 "$W/same/Perch.app/Contents/MacOS/Perch" --update-check 2>&1 | tr '\n' '|')"
serve; echo '{' > "$W/www/latest.json"; echo "half an answer: $(guard 40 "$W/same/Perch.app/Contents/MacOS/Perch" --update-check 2>&1 | tr '\n' '|')"
echo 503 > "$W/www/latest.json.code"; echo "503: $(guard 40 "$W/same/Perch.app/Contents/MacOS/Perch" --update-check 2>&1 | tr '\n' '|')"; rm "$W/www/latest.json.code"
section "an update in the running app"
rm -rf /Applications/Perch.app; ditto "$W/same/Perch.app" /Applications/Perch.app
SZ=$(stat -f %z "$W/new/Perch.zip"); release v0.19.0 "https://api.github.com/Perch.zip" "$W/www/latest.json" "$SZ"
start; dockstate; settings General; shot upd-general; puppet clickon "Check Now" --role AXButton || puppet clickon "Check" --role AXButton; sleep 2.5; shot upd-offer; wins
puppet ax $D 14 | grep -iE "update|Install|Later|Skip" | head -20
# the wrong maker first
cp "$W/other/Perch.zip" "$W/www/Perch.zip"; release v0.19.0 "https://api.github.com/Perch.zip" "$W/www/latest.json" "$(stat -f %z "$W/other/Perch.zip")"; echo 0.05 > "$W/www/Perch.zip.slow"
puppet clickon "Install and Relaunch" --role AXButton; sleep 1.5; shot upd-downloading; for i in $(seq 1 40); do puppet count "not signed" | grep -qv '^0' && break; sleep 1; done; shot upd-wrong-maker; puppet ax $D 14 | grep -i "signed by" | head -3
defaults read /Applications/Perch.app/Contents/Info.plist CFBundleShortVersionString; ls -la "$TMPDIR/TemporaryItems" /Applications 2>/dev/null | grep -i perch
# a download that stops half way
cp "$W/new/Perch.zip" "$W/www/Perch.zip"; echo 9000000 > "$W/www/Perch.zip.cut"
puppet clickon "Try Again" --role AXButton || puppet clickon "Install" --role AXButton; sleep 6; shot upd-cut; puppet ax $D 14 | grep AXStaticText | tail -8
rm -f "$W/www/Perch.zip.cut"
# cancel
echo 0.4 > "$W/www/Perch.zip.slow"; puppet clickon "Try Again" --role AXButton || puppet clickon "Install" --role AXButton; sleep 3; shot upd-cancel-1; puppet clickon Cancel --role AXButton; sleep 1.5; shot upd-cancel-2; rm "$W/www/Perch.zip.slow"
defaults write $D barHeight -float 60 2>/dev/null; BEFORE=$(pid); defaults read $D > "$OUT/defaults-before.txt"; cp "$SUP/layout.json" "$OUT/layout-before.json"
puppet clickon "Install and Relaunch" --role AXButton || puppet clickon "Install" --role AXButton
for i in $(seq 1 60); do sleep 1; [ -n "$(pid)" ] && [ "$(pid)" != "$BEFORE" ] && break; done; echo "new copy after $i s: $BEFORE -> $(pid)"
for i in 1 2 3; do sleep 1.5; shot upd-after-$i; done; wins; dockstate; pgrep -lx Perch
for i in $(seq 1 25); do puppet windows Perch | grep -q "What's New\|What’s New" && break; sleep 1; done; sleep 1; shot upd-whatsnew; wins
defaults read /Applications/Perch.app/Contents/Info.plist CFBundleShortVersionString; defaults read $D > "$OUT/defaults-after.txt"; diff "$OUT/defaults-before.txt" "$OUT/defaults-after.txt" | head -30
puppet ax $D 14 | grep -vE "AXMenu" | head -60
closewin; sleep 1; settings General; puppet clickon "Check Now" --role AXButton; sleep 2; shot upd-uptodate; closewin; closewin
quit; dockstate; unserve; hosts
section "a visitor with the released copy"
wipe; rm -rf /Applications/Perch.app; ditto "$W/rel/18/Perch.app" /Applications/Perch.app; xattr -l /Applications/Perch.app | head -3
guard 30 "$P" --license-status; guard 30 "$P" --license-check
hosts www.maxwellolander.site
open -a /Applications/Perch.app; sleep 3; shot lic-1; wins; puppet ax $D 12 | grep -v AXMenu | head -40
puppet windows Dock | head -4
puppet key return; sleep 0.8; shot lic-empty
puppet type "   "; sleep 0.3; puppet key return; sleep 0.8; shot lic-spaces
puppet key cmd+a; puppet type "PERCH-AAAAA-AAAAA-AAAAA-AAAAA"; puppet key return; sleep 2.5; shot lic-offline
serve
try() { echo "$2" > "$W/www/license.json"; rm -f "$W/www/license.json.code"; [ -n "${3:-}" ] && echo "$3" > "$W/www/license.json.code"; puppet key return; sleep 1.6; shot "lic-$1"; echo "[$1] $(puppet ax $D 12 | grep -E 'AXStaticText|AXImage' | grep -v 'Enter your\|Sends the' | head -3 | tr '\n' '|')"; }
for e in invalid revoked expired devices device unknown brandnew; do try $e "{\"ok\":false,\"error\":\"$e\"}"; done
try html "<html>Sign in to the airport network</html>"; try 500 '{"ok":false,"error":"server"}' 500; try forged '{"ok":true,"receipt":"abc.def"}'
puppet key cmd+a; puppet type " perch-aaaaa aaaaa-aaaaa-aaaaa  "; puppet key return; sleep 1.5; tail -2 "$OUT/server.txt"
printf 'Your key:\nPERCH-AAAAA-AAAAA-AAAAA-AAAAA\n' | pbcopy; puppet clickon Paste --role AXButton; sleep 0.6; shot lic-paste-mail; puppet ax $D 12 | grep AXTextField
unserve; hosts
puppet key cmd+a; puppet type "PERCH-AAAAA-AAAAA-AAAAA-AAAAA"; puppet key return; sleep 5; shot lic-real; puppet ax $D 12 | grep -E 'AXStaticText' | head -5
walk tabs 8 tab
puppet key cmd+w; sleep 1; alive && echo "cmd+w: still there" || echo "cmd+w: gone"; alive && { puppet key cmd+q; sleep 1; alive && echo "cmd+q: still there" || echo "cmd+q: gone"; }
alive && { puppet clickon "Quit Perch" --role AXButton; sleep 1.5; alive && echo "Quit Perch: still there" || echo "Quit Perch: gone"; }
guard 30 "$P" --license-status; ls "$SUP" 2>/dev/null; dockstate
section "end"
crashes; tail -5 "$OUT/perch-err.log"
