# app: 0.19.0
# os: macos-26
# minutes: 20
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }
R="$PWD"; W="$HOME/work"; mkdir -p "$W/rel" "$W/www" "$W/c"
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
make new 0.19.0 one; make other 0.19.0 two; make same 0.18.1 one
for n in new other; do (cd "$W/$n" && ditto -c -k --keepParent Perch.app Perch.zip); done
release() { python3 - "$1" "$2" "$3" "${4:-}" <<'P'
import json,sys,os
tag,link,out,size=sys.argv[1:5]
json.dump({"tag_name":tag,"draft":False,"prerelease":False,"html_url":"https://github.com/sussyswimmer/Perch/releases","body":"## New\n- The dock opens up\n- **Faster** notch panel\n\n## Fixed\n- A long line that says what was fixed, in enough words that it has to wrap at the edge of the window and go on\n"*3,
 "assets":[{"name":"Perch.zip","browser_download_url":link,"size":int(size or 0)}]},open(out,'w'))
P
}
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
serve
put() { cp "$W/$1/Perch.zip" "$W/www/Perch.zip"; release v0.19.0 "https://api.github.com/Perch.zip" "$W/www/latest.json" "$(stat -f %z "$W/$1/Perch.zip")"; }
say() { puppet ax $D 12 | grep -v AXMenu | awk '/"Perch Update"/{f=1} /"Perch Settings"/{f=0} f' | grep -E 'AXStaticText|AXButton desc' | sed -E 's/\[[0-9].*//; s/^ */    /' | cut -c1-200; }
row() { puppet ax $D 14 | grep -A7 'value="Check for updates"' | grep -E 'AXStaticText|AXButton' | sed -E 's/\[[0-9].*//; s/^ */    row: /' | cut -c1-160; }
menu() { puppet menu "$1" 2>&1 | head -40; }
section "an update in the running app"
rm -rf /Applications/Perch.app; ditto "$W/same/Perch.app" /Applications/Perch.app; put other
defaults write $D updates.checkedAt -float "$(date +%s)"
start; settings General; row; puppet axpress "Check Now" --exact --role AXButton; sleep 2.5; shot offer; say; row
section "another maker"
echo 0.08 > "$W/www/Perch.zip.slow"; puppet clickon "Install and Relaunch" --role AXButton; sleep 1; shot downloading; say
for i in $(seq 1 40); do say | grep -q "not signed" && break; sleep 1; done; shot wrong-maker; say; row
echo "on disk: $(defaults read /Applications/Perch.app/Contents/Info.plist CFBundleShortVersionString), pid $(pid)"
section "try again after a failure"
put new; puppet clickon Close --role AXButton; sleep 0.6; wins | grep -c "Perch Update"
puppet axpress "Install 0.19.0…" --exact --role AXButton; sleep 1.5; shot again-from-settings; say; puppet clickon Close --role AXButton; sleep 0.6
puppet axpress "Install 0.19.0…" --exact --role AXButton; sleep 1.5; echo "a second time:"; say; puppet clickon Close --role AXButton; sleep 0.6
puppet axpress "Check Now" --exact --role AXButton; sleep 2.5; echo "after Check Now:"; say
section "cancel"
echo 0.4 > "$W/www/Perch.zip.slow"; puppet clickon "Install and Relaunch" --role AXButton; sleep 2.5; shot cancel-1; say; puppet clickon Cancel --role AXButton; sleep 1.5; shot cancel-2; say
section "the update"
rm -f "$W/www/Perch.zip.slow"; defaults write $D barHeight -float 60; BEFORE=$(pid); defaults read $D > "$OUT/defaults-before.txt"
puppet clickon "Install and Relaunch" --role AXButton
( for i in $(seq 1 120); do echo "$(date +%S).$(($(date +%N 2>/dev/null | cut -c1-1 || echo 0))) pids=$(pgrep -x Perch | tr '\n' ' ') autohide=$(defaults read com.apple.dock autohide 2>/dev/null || echo -)"; sleep 0.15; done | uniq -f1 > "$OUT/handover.txt" ) &
for i in $(seq 1 60); do sleep 0.5; [ -n "$(pid)" ] && [ "$(pid)" != "$BEFORE" ] && break; done; echo "new copy: $BEFORE -> $(pid)"
for i in 1 2 3 4 5; do sleep 1.2; shot after-$i; done; sleep 6; shot after-6; wins; dockstate; cat "$OUT/handover.txt"
echo "on disk: $(defaults read /Applications/Perch.app/Contents/Info.plist CFBundleShortVersionString), $(pgrep -x Perch | wc -l) running"; codesign --verify --deep --strict /Applications/Perch.app && echo "signature fine"
defaults read $D > "$OUT/defaults-after.txt"; diff "$OUT/defaults-before.txt" "$OUT/defaults-after.txt" | head -30; ls -d "$TMPDIR"/TemporaryItems/* "$HOME"/Library/Caches/TemporaryItems/* 2>/dev/null | head
puppet key cmd+w; sleep 0.6; echo "cmd+w on What's New: $(wins | grep -c "What.s New")"; puppet clickon Done --role AXButton; sleep 0.6
settings General; row; puppet axpress "Check Now" --exact --role AXButton; sleep 2.5; shot uptodate; row; say
quit; sleep 1; dockstate; start; sleep 2; wins; echo "the page does not come twice: $(wins | grep -c "What.s New")"
quit; unserve; hosts
section "end"
crashes; tail -5 "$OUT/perch-err.log"
