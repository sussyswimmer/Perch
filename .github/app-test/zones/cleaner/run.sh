# app: 0.19.0
# os: macos-26
# minutes: 40
source .github/app-test/zones/cleaner/tools.sh
[ -x "$T/bits" ] || swiftc -O "$ZD/bits.swift" -o "$T/bits" 2>&1 | grep error:
F="$HOME/FinderTest"; mkdir -p "$F"
fdo() { guard 20 osascript -e "tell application \"Finder\" to $1" 2>&1; }
fsel() { fdo "select (POSIX file \"$1\" as alias)" >/dev/null; sleep 0.4; }
fopen() { osascript -e 'tell application "Finder" to activate' -e "tell application \"Finder\" to open (POSIX file \"$1\" as alias)" -e 'tell application "Finder" to set bounds of front window to {300,120,1300,700}' -e "tell application \"Finder\" to set current view of front window to ${2:-list view}" >/dev/null 2>&1; sleep 1.2; }
fclose() { fdo "close every window" >/dev/null; sleep 0.4; }
fwhere() { fdo "return POSIX path of (target of front window as alias)"; }
fset() { rm -rf "$F"; mkdir -p "$F/box" "$F/inner/deep"; local n; for n in alpha beta gamma; do echo "$n" > "$F/$n.txt"; done; echo old > "$F/box/alpha.txt"; }
ls1() { (cd "$1" && find . -mindepth 1 | sort | tr '\n' ' '); echo; }
trash() { ls -A ~/.Trash | tr '\n' ' '; echo; }

section "0 what macOS itself does"
guard 40 "$T/bits" files "$HOME/bits-files"
osascript -e 'tell application "Finder" to return name of startup disk'

section "1 every Finder option on"
fset; quit
on finder.cut finder.returnOpens finder.deleteTrash finder.escUp finder.pasteAsFile finder.reopenTab finder.quitCloses files.renameKey finder.invert finder.moveCopy finder.newFile finder.middleClick
start; closewin
fopen "$F"; puppet front; shot finder
echo "-- F2, a new name, two times Delete"
fsel "$F/alpha.txt"; puppet key f2; sleep 0.7; puppet type "omega12"; puppet key delete delete; puppet key return; sleep 0.8; ls1 "$F"; trash
echo "-- ⇧Return, cut and paste of text inside the name"
fsel "$F/beta.txt"; puppet key shift+return; sleep 0.7; puppet key cmd+a; puppet key cmd+x; sleep 0.4; puppet type "x-"; puppet key cmd+v; sleep 0.3; puppet key return; sleep 0.8; ls1 "$F"; trash; echo "clipboard: $(pbpaste)"
echo "-- Esc during a rename"
fsel "$F/gamma.txt"; puppet key f2; sleep 0.7; puppet type "zzz"; puppet key esc; sleep 0.6; ls1 "$F"; fwhere
for v in "icon view" "column view"; do
  echo "-- the same in $v"; fset; sleep 0.5; fopen "$F" "$v"
  fsel "$F/alpha.txt"; puppet key f2; sleep 0.7; puppet type "omega12"; puppet key delete delete; puppet key return; sleep 0.8; ls1 "$F"; trash
done
echo "-- how soon after F2 a Delete goes to the name"
for gap in 0 0.05 0.1 0.2 0.35; do fset; sleep 0.6; fopen "$F"; fsel "$F/alpha.txt"; "$T/bits" quick 120 51 $gap; sleep 0.8; [ -e "$F/alpha.txt" ] && echo "gap $gap: the file is there" || echo "gap $gap: THE FILE IS GONE"; puppet key esc; sleep 0.3; ls1 "$F"; done; trash
echo "-- how soon after ⇧Return"
for gap in 0 0.05 0.1 0.2 0.35; do fset; sleep 0.6; fopen "$F"; fsel "$F/alpha.txt"; "$T/bits" quickshift 36 51 $gap; sleep 0.8; [ -e "$F/alpha.txt" ] && echo "gap $gap: the file is there" || echo "gap $gap: THE FILE IS GONE"; puppet key esc; sleep 0.3; done
echo "-- Delete in the search field"
fset; fopen "$F"; fsel "$F/alpha.txt"; puppet key cmd+f; sleep 1; puppet type "abc"; puppet key delete; sleep 1; ls1 "$F"; shot search; puppet key esc; sleep 0.5; puppet key esc; sleep 0.5
echo "-- Quick Look, then Delete, Return and Esc"
fclose; fopen "$F"; fsel "$F/alpha.txt"; puppet key space; sleep 1.5; shot quicklook; puppet windows | grep -v Perch | head -5; puppet key delete; sleep 0.6; ls1 "$F"; puppet key esc; sleep 0.8; fwhere
echo "-- an open menu: Esc, and Return on an item"
fsel "$F/alpha.txt"; c=$(AXAPP=Finder puppet center "alpha.txt" 2>/dev/null); echo "alpha at $c"; puppet rclick $c; sleep 1; shot menu; puppet key esc; sleep 0.8; shot menu-after-esc; fwhere
puppet rclick $c; sleep 1; puppet type "dup"; sleep 0.4; puppet key return; sleep 1.5; ls1 "$F"; shot menu-after-return; puppet key esc; sleep 0.4
echo "-- Return opens, Esc goes up, Delete trashes"
fclose; fopen "$F"; fsel "$F/inner"; puppet key return; sleep 1; fwhere; puppet key esc; sleep 1; fwhere; fsel "$F/gamma.txt"; puppet key delete; sleep 1; ls1 "$F"; trash
echo "-- on the desktop"
echo d > "$HOME/Desktop/desk.txt"; fclose; sleep 1; fdo "select (POSIX file \"$HOME/Desktop/desk.txt\" as alias)"; puppet key f2; sleep 0.7; puppet type "desk12"; puppet key delete delete; puppet key return; sleep 0.8; ls ~/Desktop; fdo "select every item of desktop" >/dev/null; puppet key delete; sleep 1; ls ~/Desktop

section "2 cut and paste"
echo "-- same name at the target, the question is cancelled, then ⌘V again"
fset; fclose; fopen "$F"; fsel "$F/alpha.txt"; puppet key cmd+x; sleep 0.8; shot cut; fopen "$F/box"; puppet key cmd+v; sleep 1.5; shot same-name; puppet key esc; sleep 1; ls1 "$F"
puppet key cmd+v; sleep 1.5; shot same-name-2; AXAPP=Finder puppet axpress "Keep Both" --role AXButton; sleep 1; ls1 "$F"
echo "-- a folder into itself"
fset; fclose; fopen "$F"; fsel "$F/inner"; puppet key cmd+x; sleep 0.8; fopen "$F/inner"; puppet key cmd+v; sleep 1.5; shot into-itself; puppet key return; sleep 0.5; puppet key esc; ls1 "$F"
echo "-- cut, then another file is copied"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; fsel "$F/gamma.txt"; puppet key cmd+c; sleep 0.5; fopen "$F/box"; puppet key cmd+v; sleep 1.2; ls1 "$F"
echo "-- to another volume"
hdiutil create -size 20m -fs APFS -volname PROBEVOL "$HOME/probevol.dmg" -quiet; hdiutil attach "$HOME/probevol.dmg" -quiet; sleep 1
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; fopen /Volumes/PROBEVOL; puppet key cmd+v; sleep 2; ls1 "$F"; ls /Volumes/PROBEVOL
echo "-- a plain cut and paste, and the same with Perch gone in between"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; fopen "$F/box"; puppet key cmd+v; sleep 1.2; ls1 "$F"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key cmd+x; sleep 0.8; quit; fopen "$F/box"; puppet key cmd+v; sleep 1.2; ls1 "$F"; start; closewin

section "3 move to, copy to, invert, paste as a file, reopen"
goto() { sleep 1.5; shot "$2"; puppet key cmd+shift+g; sleep 1; puppet type "$1"; sleep 0.8; puppet key return; sleep 1.2; puppet key return; sleep 1.8; }
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key ctrl+opt+shift+m; goto "$F/box" move-panel; ls1 "$F"
echo "-- to the folder it is in"
fopen "$F"; fsel "$F/gamma.txt"; puppet key ctrl+opt+shift+m; goto "$F" move-same; ls1 "$F"
echo "-- a folder copied into itself"
fopen "$F"; fsel "$F/inner"; puppet key ctrl+opt+shift+c; goto "$F/inner" copy-inside; sleep 3; find "$F/inner" | wc -l; find "$F/inner" | tail -2 | cut -c1-300; shot copy-inside-after
echo "-- a name with a line break"
fset; printf 'one' > "$F/gam"; printf 'two' > "$F/gam
ma"; fopen "$F"; osascript -e "tell application \"Finder\" to select (every item of (POSIX file \"$F\" as alias) whose name contains return or name contains linefeed)" >/dev/null 2>&1; sleep 0.4; puppet key ctrl+opt+shift+m; goto "$F/box" move-break; ls "$F" "$F/box" | cat -v
echo "-- invert"
fset; fclose; fopen "$F"; fsel "$F/beta.txt"; puppet key ctrl+opt+cmd+a; sleep 1.2; fdo "return name of (selection as list)"; fdo "return count of (selection as list)"
echo "-- text and ⌘V"
printf 'hello there' | pbcopy; puppet key cmd+v; sleep 1.8; ls1 "$F"; puppet key esc; sleep 0.5
echo "-- text and ⌘V in a name"
fopen "$F"; fsel "$F/beta.txt"; puppet key f2; sleep 0.7; puppet key cmd+a; puppet key cmd+v; sleep 0.4; puppet key return; sleep 0.8; ls1 "$F"
echo "-- a closed window comes back"
fclose; fopen "$F/box"; sleep 1.5; puppet key cmd+w; sleep 1.5; fdo "return count of Finder windows"; puppet key cmd+shift+t; sleep 1.5; fdo "return count of Finder windows"; fwhere; puppet key cmd+q; sleep 1; fdo "return count of Finder windows"

section "4 New File"
pluginkit -m -i dev.perch.Perch.FinderSync; pane Finder 1; shot finder-pane; detail | tail -40; closewin
fset; fclose; fopen "$F" "icon view"; sleep 1; puppet rclick 1200 640; sleep 1.5; shot new-file-menu; AXAPP=Finder puppet find "New File" | head -3; puppet key esc
defaults read com.apple.finder FXICloudDriveDesktop 2>/dev/null

section "5 the options of run 3 that were below the fold"
quit; off finder.cut finder.returnOpens finder.deleteTrash finder.escUp finder.pasteAsFile finder.reopenTab finder.quitCloses files.renameKey finder.invert finder.moveCopy finder.newFile finder.middleClick
tiles() { one com.apple.WindowManager EnableTilingByEdgeDrag; one com.apple.WindowManager EnableTopTilingByEdgeDrag; }
echo before; tiles; start; pane Windows; press "Turn It Off for Me"; shot tiling-off; echo off; tiles; press "Turn It Back On"; echo "back on"; tiles
press "Turn It Off for Me"; quit; echo "off, then quit"; tiles; start; sleep 1; echo "open again"; tiles; force; sleep 6; echo "after kill -9"; tiles; start; quit; echo "opened and quit"; tiles; defaults delete $D tiling.turnedOffSystem 2>/dev/null
clip() { one -host com.apple.coreservices.useractivityd ClipboardSharingEnabled; }
start; pane Tools; flip "Keep the clipboard off other devices"; echo on; clip; flip "Keep the clipboard off other devices"; echo off; clip
pane "Mouse & Keyboard"; flip "One key for ⌃⌥⇧⌘"; hidutil property --get UserKeyMapping | tr -d '\n '; echo; flip "One key for ⌃⌥⇧⌘"; hidutil property --get UserKeyMapping | tr -d '\n '; echo; quit

section "6 holding, and a French keyboard"
mkapp "$HOME/Applications/Quitter.app" com.probe.quitter
q() { pkill -x Quitter; sleep 0.3; open "$HOME/Applications/Quitter.app"; sleep 1.5; echo "front: $(puppet front)"; }
is() { pgrep -x Quitter >/dev/null && echo "$1: still open" || echo "$1: it quit"; }
said() { AXAPP=Quitter puppet ax | grep AXTextArea | head -1; }
on keys.quitHold; start; closewin; for t in 1 2; do q; "$T/bits" hold 12 0.25; sleep 1; is "held 0.25 s"; ("$T/bits" hold 12 1.6 &) ; sleep 0.45; shot hold; sleep 2; is "held 1.6 s"; done
quit; off keys.quitHold; "$T/bits" layout com.apple.keylayout.French
echo "-- ⌘A of a French keyboard, then Delete: no option, then with ⌘Q pressed twice"
q; said; puppet key cmd+q; sleep 0.3; puppet key delete; sleep 0.4; said; is "no option"
on keys.doubleTap; start; closewin; for t in 1 2; do q; said; puppet key cmd+q; puppet windows Perch; shot french; sleep 0.5; puppet key delete; sleep 0.4; said; puppet key cmd+a; sleep 1; is "⌘Q pressed once, with the option"; done
quit; off keys.doubleTap; "$T/bits" layout com.apple.keylayout.US; pkill -x Quitter

section "7 apps left unused, with work that is not saved"
defaults write $D apps.autoQuitRules -string '[{"id":"1","bundle":"com.apple.TextEdit","name":"TextEdit","minutes":1,"hide":false},{"id":"2","bundle":"com.probe.quitter","name":"Quitter","minutes":1,"hide":false}]'; on apps.autoQuit
start; pane "Apps & System"; shot rules; closewin; q; open -a TextEdit; sleep 2.5; puppet key esc; sleep 0.5; puppet key cmd+n; sleep 1; puppet type "not saved anywhere"; sleep 1; open -a Finder; date +%T
for i in $(seq 1 10); do sleep 12; echo "$(date +%T) TextEdit $(pgrep -x TextEdit) Quitter $(pgrep -x Quitter)"; done; shot unused; AXAPP=TextEdit guard 10 puppet ax | grep -v Ruler | head -20
quit; off apps.autoQuit apps.autoQuitRules; pkill -x TextEdit

section "8 the Updates tab"
W="$T/web"; mkdir -p "$W"; cat > "$T/ssl.cnf" <<'X'
[req]
distinguished_name=dn
x509_extensions=v3
prompt=no
[dn]
CN=localhost
[v3]
subjectAltName=DNS:localhost
basicConstraints=critical,CA:true
extendedKeyUsage=serverAuth
keyUsage=digitalSignature,keyCertSign
X
openssl req -x509 -newkey rsa:2048 -nodes -days 90 -keyout "$T/key.pem" -out "$T/cert.pem" -config "$T/ssl.cnf" 2>/dev/null
sudo security authorizationdb write com.apple.trust-settings.admin allow >/dev/null 2>&1; guard 30 sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$T/cert.pem"
cat > "$T/serve.py" <<'X'
import http.server, ssl, sys, os
os.chdir(sys.argv[1])
s = http.server.ThreadingHTTPServer(("127.0.0.1", 8443), http.server.SimpleHTTPRequestHandler)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(sys.argv[2], sys.argv[3]); s.socket = c.wrap_socket(s.socket, server_side=True); s.serve_forever()
X
python3 "$T/serve.py" "$W" "$T/cert.pem" "$T/key.pem" > "$T/web.log" 2>&1 & WEB=$!; sleep 2
feed() { echo "<rss xmlns:sparkle=\"http://www.andymatuschak.org/xml-namespaces/sparkle\"><channel>$2</channel></rss>" > "$W/$1.xml"; }
item() { echo "<item><enclosure url=\"https://localhost:8443/../../x.zip\" sparkle:version=\"$1\" sparkle:shortVersionString=\"$2\" sparkle:edSignature=\"d3Jvbmc=\" $3/></item>"; }
app() { mkapp "/Applications/$1.app" "com.probe.$(echo "$1" | tr A-Z a-z)" "$2" "<key>SUFeedURL</key><string>${3:-https://localhost:8443/$1.xml}</string>"; }
app FeedNew 1.0; feed FeedNew "$(item 2.0 2.0)"; app FeedOlder 3.0; feed FeedOlder "$(item 2.0 2.0)"; app FeedSame 1.0; feed FeedSame "$(item 1.0 1.0)"
app FeedBeta 1.0; feed FeedBeta "$(item 1.0b2 1.0b2)"; app FeedRc 2.0; feed FeedRc "$(item 2.0-rc1 2.0-rc1)"; app FeedFinal 2.0b3; feed FeedFinal "$(item 2.0 2.0)"
app FeedWindows 1.0; feed FeedWindows "$(item 1.0 1.0)$(item 9.0 9.0 'sparkle:os="windows"')"; app FeedBroken 1.0; echo '<rss><channel><item>' > "$W/FeedBroken.xml"; app FeedGone 1.0; app FeedHttp 1.0 http://localhost:8080/FeedHttp.xml
curl -s -o /dev/null -w "curl says %{http_code}\n" --cacert "$T/cert.pem" https://localhost:8443/FeedNew.xml
start; cleaner; apps_open; tap 'AXButton desc="Updates' 1 3; waitfor 'up to date|[0-9]+ updates?"' 90; sleep 5; shot updates; detail | head -60
echo "-- the server is gone and every check fails"; kill $WEB; rm -rf /Applications/FeedBeta.app /Applications/FeedRc.app; tap 'AXButton desc="Check Again"' 1 3; sleep 15; shot updates-no-server; detail | head -40
section "end"
cpu; crashes; head -30 "$OUT/perch-err.log"; quit
