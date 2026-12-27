# app: 0.19.0
# os: macos-15
# minutes: 40
source .github/app-test/zones/cleaner/tools.sh
L="$HOME/Library"; C="$L/Caches"; A=/Applications
full() { # full ID NAME: what an app leaves
  put "$L/Application Support/$1/data.json"; blob "$C/$1/c.bin" 2000000; plistfile "$L/Preferences/$1.plist"
  put "$L/HTTPStorages/$1/x"; put "$L/WebKit/$1/x"; blob "$L/Logs/$1/l.log" 100000; put "$L/Saved Application State/$1.savedState/w"
  put "$L/Application Support/$2/by-name"
}
seen() { there "$1" "$L/Application Support/$2/data.json" "$C/$2" "$L/Preferences/$2.plist" "$L/HTTPStorages/$2" "$L/WebKit/$2" "$L/Logs/$2" "$L/Saved Application State/$2.savedState" "$L/Application Support/$3/by-name"; }
move() { shot "$1-sheet"; dump | grep -A60 AXSheet | grep AXStaticText | sed 's/ \[.*//' | head -40; tap 'AXButton desc="Move to Trash"' 1 3; shot "$1-after"; detail | grep -E "Trash|reset|could|password|Quit" ; }
only() { local i; for i in 1 2 3; do dump | grep -q 'desc="Search settings"' || return 0; osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"$D\") to click (first button of (first window whose name is \"Perch Settings\") whose subrole is \"AXCloseButton\")" >/dev/null 2>&1; sleep 0.8; done; echo "Settings is still open"; }
section "11 the app is opened while the question is on screen"
mkapp $A/ProbeLate.app com.probe.late; full com.probe.late ProbeLate
mkapp $A/ProbeReset.app com.probe.reset; full com.probe.reset ProbeReset; chflags uchg "$L/Application Support/com.probe.reset/data.json" "$L/Application Support/com.probe.reset"
mkapp "$HOME/Tools/ProbeLink.app" com.probe.link; full com.probe.link ProbeLink; ln -sfn "$HOME/Tools/ProbeLink.app" $A/ProbeLink.app
mkapp $A/ProbeSolo.app com.probe.solo 1.0 "" SUITE12345; mkdir -p $A/Suite/Tools; mkapp $A/Suite/Tools/ProbeDeep.app com.probe.deep 1.0 "" SUITE12345; put "$L/Group Containers/SUITE12345.shared/both"
start; cleaner; only; apps_open; shot apps
choose ProbeLate; tap 'AXButton desc="Uninstall…"' 1 1.5; open -g $A/ProbeLate.app; sleep 2; puppet front; pgrep -fl ProbeLate; move late; echo "still running:"; pgrep -fl ProbeLate; seen $A/ProbeLate.app com.probe.late ProbeLate; pkill -f ProbeLate.app
section "12 reset, with one folder that cannot go"
choose ProbeReset; tap 'AXButton desc="Reset…"' 1 1.5; move reset; seen $A/ProbeReset.app com.probe.reset ProbeReset
section "13 an app that is a link in Applications"
choose ProbeLink; shot link; tap 'AXButton desc="Uninstall…"' 1 1.5; move link; seen "$HOME/Tools/ProbeLink.app" com.probe.link ProbeLink; there $A/ProbeLink.app
section "14 one team, two apps"
choose ProbeSolo; shot team; detail | grep -A4 -i "shared"; tap 'AXButton desc="Uninstall…"' 1 1.5; move team; there $A/ProbeSolo.app $A/Suite/Tools/ProbeDeep.app "$L/Group Containers/SUITE12345.shared/both"
echo "-- in the Trash"; ls -A ~/.Trash | tr '\n' ' '; echo

section "15 the Updates tab, with the server and without"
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
upd() { sleep 4; shot "$1"; detail | grep -iE 'update|FeedNew|FeedBeta|FeedRc|FeedWindows|checked' | grep -v 'Applications'; }
apps_rescan; tap 'AXButton desc="Updates' 1 3; waitfor 'up to date|[0-9]+ updates?"' 90; upd updates-on
kill $WEB; sleep 1; for t in 1 2; do tap 'AXButton desc="Check Again"' 1 3; waitfor 'up to date|[0-9]+ updates?"' 90; upd updates-off; done
quit; rm -rf $A/Feed*.app

section "16 edge tiling, twice"
tiles() { one com.apple.WindowManager EnableTilingByEdgeDrag; one com.apple.WindowManager EnableTopTilingByEdgeDrag; }
for t in 1 2; do defaults delete com.apple.WindowManager EnableTilingByEdgeDrag 2>/dev/null; defaults delete com.apple.WindowManager EnableTopTilingByEdgeDrag 2>/dev/null
echo before; tiles; start; pane Windows; press "Turn It Off for Me"; echo off; tiles; force; sleep 8; echo "after kill -9"; tiles; start; closewin; quit; echo "opened and quit"; tiles; defaults delete $D tiling.turnedOffSystem 2>/dev/null; done

section "17 Caps Lock, once more"
hid() { hidutil property --get UserKeyMapping | tr -d '\n '; echo; }; on keys.super
hidutil property --set '{"UserKeyMapping":[]}' >/dev/null
for t in 1 2; do start; closewin; sleep 2; echo "on:"; hid; force; sleep 5; echo "after kill -9:"; hid; hidutil property --set '{"UserKeyMapping":[]}' >/dev/null; start; closewin; sleep 3; echo "opened again, the option is on ($(defaults read $D keys.super)):"; hid; quit; echo "quit:"; hid
start; closewin; sleep 2; echo "opened after a quit:"; hid; hidutil property --set '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x700000039,"HIDKeyboardModifierMappingDst":0x70000006D},{"HIDKeyboardModifierMappingSrc":0x700000064,"HIDKeyboardModifierMappingDst":0x700000035}]}' >/dev/null; echo "another tool adds a key:"; hid; quit; echo "Perch quit:"; hid; done
off keys.super; hidutil property --set '{"UserKeyMapping":[]}' >/dev/null

section "22 move and copy, once more"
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
goto() { sleep 1.8; shot "$2"; printf '%s' "$1" | pbcopy; puppet key cmd+shift+g; sleep 1.5; puppet key cmd+a; puppet key cmd+v; sleep 1.2; shot "$2-path"; puppet key return; sleep 1.5; shot "$2-there"; puppet key return; sleep 2.5; shot "$2-after"; if dump | grep -qE 'AXButton desc="?(Move|Copy) Here'; then echo "the panel is still open"; puppet key esc esc; sleep 1; fi; }
on finder.moveCopy finder.reopenTab finder.quitCloses finder.cut; start; closewin
for t in 1 2; do fset; fclose; fopen "$F"; fsel "$F/gamma.txt"; puppet key ctrl+opt+shift+m; goto "$F" same$t; ls1 "$F"; done
for t in 1 2; do fset; blob "$F/inner/deep/big.bin" 5000000; blob "$F/inner/a.bin" 5000000; fopen "$F"; fsel "$F/inner"; puppet key ctrl+opt+shift+c; goto "$F/inner" inside$t; sleep 3; find "$F/inner" | wc -l; find "$F/inner" -name '*.bin' | wc -l; du -sh "$F/inner"; done
fset; fopen "$F"; fsel "$F/gamma.txt"; puppet key ctrl+opt+shift+m; goto "$F/box" other; ls1 "$F"
echo "-- a name with a line break"
fset; printf 'one' > "$F/gam"; printf 'two' > "$F/gam
ma"; fopen "$F"; fdo "select (every item of folder \"FinderTest\" of home whose name contains (ASCII character 10))" | tr '\n' ' '; echo; puppet key ctrl+opt+shift+m; goto "$F/box" break; ls "$F" "$F/box" | cat -v; cat "$F/box/gam" 2>/dev/null; echo
echo "-- cut, Stop, then ⌘V again"
for t in 1 2; do fset; fclose; fopen "$F"; fsel "$F/alpha.txt"; puppet key cmd+x; sleep 0.8; fopen "$F/box"; puppet key cmd+v; sleep 1.5; shot stop$t; AXAPP=Finder puppet ax Finder 12 | grep -iE "you’re|you're" | head -2; AXAPP=Finder puppet axpress Stop --role AXButton; sleep 1; puppet key cmd+v; sleep 1.5; shot stop$t-again; AXAPP=Finder puppet axpress "Keep Both" --role AXButton; sleep 1; ls1 "$F"; done

section "23 closed windows, ⌘Q and New File"
nwin() { echo "$1: $(fdo "return count of Finder windows") windows"; }
for t in 1 2; do fset; fclose; fopen "$F"; sleep 2; fopen "$F/box"; sleep 2; nwin two; puppet key cmd+w; sleep 2; nwin "after ⌘W"; puppet key cmd+shift+t; sleep 2; shot reopen$t; nwin "after ⇧⌘T"; fwhere; done
fclose; sleep 1; fopen "$F/box"; sleep 2; puppet key cmd+w; sleep 2; nwin "the last one closed"; puppet key cmd+shift+t; sleep 2; nwin "after ⇧⌘T"; fwhere
fopen "$F"; sleep 1; echo "Finder $(pgrep -x Finder)"; nwin before; puppet key cmd+q; sleep 2; nwin "after ⌘Q"; echo "Finder $(pgrep -x Finder)"
quit; off finder.moveCopy finder.reopenTab finder.quitCloses finder.cut finder.newFile; start; pane Finder 1; p=$(reach "value=\"Add New File to Finder's menu\""); echo "the row is at $p"; [ -n "$p" ] && puppet click 1302 ${p#* }; sleep 3; shot new-file-on; defaults read $D finder.newFile; pluginkit -m -i dev.perch.Perch.FinderSync; detail | grep -i extension
closewin; killall Finder; sleep 4; fset; fclose; fopen "$F" "icon view"; sleep 2; puppet rclick 900 500; sleep 2; shot new-file-menu
p=$(AXAPP=Finder puppet find "New File" --exact | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2); exit}'); echo "New File at $p"
if [ -n "$p" ]; then puppet move $p; sleep 1.5; shot new-file-kinds; AXAPP=Finder puppet find "Text" | head -4; AXAPP=Finder puppet clickon "Markdown" || AXAPP=Finder puppet clickon "Text File"; sleep 2; shot new-file-made; ls1 "$F"; else puppet key esc; fi
quit

section "24 what the Trash does with a standard folder"
ls -led ~/Documents ~/Music ~/Tools
cat > "$T/tr.swift" <<'X'
import Foundation
for n in ["Music", "Tools"] { do { try FileManager.default.trashItem(at: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(n), resultingItemURL: nil); print(n, "went") } catch { print(n, "stayed:", error.localizedDescription) } }
X
swiftc "$T/tr.swift" -o "$T/tr" 2>&1 | grep error:; "$T/tr"
section "end"
crashes; head -20 "$OUT/perch-err.log"
# run 1798373230
# run 1798376671
