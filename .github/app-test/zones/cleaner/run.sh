# app: 0.19.0
# os: macos-26
# minutes: 40
source .github/app-test/zones/cleaner/tools.sh
[ -x "$T/bits" ] || swiftc -O "$ZD/bits.swift" -o "$T/bits" 2>&1 | grep error:
flip() { puppet hoveron "$1" --exact --role AXStaticText >/dev/null || { echo "no option $1"; return 1; }; sleep 0.4; local p; p=$(dump | awk -v t="value=\"$1\"" 'index($0,t){f=1;next} f&&/AXSwitch/{print;exit}' | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) ([0-9]+)x([0-9]+)\].*/\1 \2 \3 \4/' | awk '{print int($1+$3/2), int($2+$4/2)}'); [ -n "$p" ] || { echo "no switch $1"; return 1; }; puppet click $p; echo "flipped $1 at $p"; sleep 1.2; }
on() { local k; for k in "$@"; do defaults write $D "$k" -bool true; done; }
off() { local k; for k in "$@"; do defaults delete $D "$k" 2>/dev/null; done; }
one() { local host="" ; [ "$1" = -host ] && { host=-currentHost; shift; }; local v; v=$(defaults $host read "$1" "$2" 2>/dev/null) && echo "  $1 $2 = $v ($(defaults $host read-type "$1" "$2" 2>/dev/null | sed 's/Type is //'))" || echo "  $1 $2 = not set"; }
vals() { one NSGlobalDomain NSDragAndDropTextDelay; one com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile; one -host com.apple.coreservices.useractivityd ClipboardSharingEnabled; one com.apple.WindowManager EnableTilingByEdgeDrag; one com.apple.WindowManager EnableTopTilingByEdgeDrag; echo "  keys: $(hidutil property --get UserKeyMapping | tr -d '\n ') caps wait: $(hidutil property --get CapsLockDelayOverride | tr -d '\n ')"; }
all() { local d; mkdir -p "$T/$1"; for d in NSGlobalDomain com.apple.dock com.apple.finder com.apple.WindowManager com.apple.TextEdit com.apple.symbolichotkeys com.apple.screencapture com.apple.HIToolbox com.apple.spaces com.apple.controlcenter com.apple.universalaccess com.apple.Safari com.apple.menuextra.clock com.apple.systemuiserver com.apple.AppleMultitouchTrackpad com.apple.ncprefs; do defaults export $d - 2>/dev/null > "$T/$1/$d.txt"; defaults -currentHost export $d - 2>/dev/null > "$T/$1/host-$d.txt"; done; }
cmp2() { diff -r "$T/$1" "$T/$2" | grep '^[<>d]' | cut -c1-200 | head -${3:-60}; }
KEYS="system.noTextClippings apps.textEditBlank files.noUniversalClipboard keys.super keys.capsNoDelay"

section "1 nothing was set before"
quit; for k in $KEYS; do off $k; done
defaults delete NSGlobalDomain NSDragAndDropTextDelay 2>/dev/null; defaults delete com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile 2>/dev/null
echo before; vals; all before
start; closewin; sleep 2; echo "Perch open, options off"; vals; quit; sleep 1; all opened; echo "-- what an open and quit of Perch changes"; cmp2 before opened
on $KEYS; start; closewin; sleep 2; echo on; vals; ls "$SUP" | tr '\n' ' '; quit; sleep 1; echo "after quit"; vals; all quitted; cmp2 before quitted
start; closewin; sleep 2; echo "on again"; vals; pgrep -fl watchdog; force; sleep 6; echo "after kill -9"; vals; all killed; cmp2 before killed
echo "-- opened again with the options on"; start; closewin; sleep 2; vals
pane "Apps & System"; flip "Dragged text never makes a clipping file"; flip "TextEdit opens a blank document"; shot apps-system
pane "Tools"; flip "Keep the clipboard off other devices"; pane "Mouse & Keyboard"; flip "One key for ⌃⌥⇧⌘"; flip "Caps Lock reacts at once"; shot mouse-keyboard; closewin
echo "switched off in Settings"; vals; quit; echo "and quit"; vals

section "2 other values were set before"
defaults write NSGlobalDomain NSDragAndDropTextDelay -float 0.25; defaults write com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile -bool true; defaults -currentHost write com.apple.coreservices.useractivityd ClipboardSharingEnabled -bool true
hidutil property --set '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x700000064,"HIDKeyboardModifierMappingDst":0x700000035}]}' >/dev/null
echo before; vals; on $KEYS; start; closewin; sleep 2; echo on; vals; quit; echo "after quit"; vals
start; closewin; sleep 2; force; sleep 6; echo "after kill -9"; vals
hidutil property --set '{"UserKeyMapping":[]}' >/dev/null
echo "-- the key mapping is made by another tool after Perch made its own"
start; closewin; sleep 2; hidutil property --get UserKeyMapping | tr -d '\n '; echo; hidutil property --set '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x700000039,"HIDKeyboardModifierMappingDst":0x70000006D},{"HIDKeyboardModifierMappingSrc":0x700000064,"HIDKeyboardModifierMappingDst":0x700000035}]}' >/dev/null; quit; echo "after quit"; vals
echo "-- Caps Lock: killed, then the mapping is gone as after a restart of the Mac"
start; closewin; sleep 2; force; hidutil property --set '{"UserKeyMapping":[]}' >/dev/null; start; closewin; sleep 3; echo "Perch open, the option is on"; defaults read $D keys.super; vals; quit; for k in $KEYS; do off $k; done

section "3 edge tiling of macOS"
defaults delete com.apple.WindowManager EnableTilingByEdgeDrag 2>/dev/null; defaults delete com.apple.WindowManager EnableTopTilingByEdgeDrag 2>/dev/null
echo before; vals | grep Tiling; start; pane Windows; puppet hoveron "Turn It Off for Me" --role AXButton; shot tiling; puppet clickon "Turn It Off for Me" --role AXButton; sleep 1; echo off; vals | grep Tiling; puppet clickon "Turn It Back On" --role AXButton; sleep 1; echo "back on"; vals | grep Tiling
puppet clickon "Turn It Off for Me" --role AXButton; sleep 1; closewin; quit; echo "off, then quit"; vals | grep Tiling; start; closewin; sleep 1; echo "open again"; vals | grep Tiling; force; sleep 6; echo "after kill -9"; vals | grep Tiling; start; closewin; quit; echo "opened and quit"; vals | grep Tiling; defaults delete $D tiling.turnedOffSystem

section "4 the switches of macOS in the launcher"
one com.apple.dock wvous-tl-corner; one NSGlobalDomain _HIHideMenuBar; one NSGlobalDomain com.apple.keyboard.fnState; one com.apple.WindowManager StandardHideWidgets; one com.apple.WindowManager StageManagerHideWidgets

section "5 quitting twice, holding, and other layouts"
mkapp "$HOME/Applications/Quitter.app" com.probe.quitter
q() { pkill -x Quitter; sleep 0.3; open "$HOME/Applications/Quitter.app"; sleep 1.5; echo "front: $(puppet front)"; }
is() { pgrep -x Quitter >/dev/null && echo "$1: still open" || echo "$1: it quit"; }
hold1() { puppet down cmd cmd; puppet down q cmd; sleep "$1"; puppet up q cmd; puppet up cmd; }
q; puppet key cmd+q; sleep 1; is "no option, once"
on keys.doubleTap; start; closewin; q; puppet key cmd+q; sleep 0.25; shot twice-prompt; sleep 1; is "twice: pressed once"; puppet key cmd+q cmd+q; sleep 1; is "twice: pressed twice"
q; puppet key cmd+w; sleep 1; puppet windows Quitter; puppet key cmd+w cmd+w; sleep 1; puppet windows Quitter; is "twice: ⌘W twice"
echo "-- one press on each of two apps"; q; puppet key cmd+q; open -a TextEdit; sleep 0.3; puppet front; puppet key cmd+q; sleep 1; pgrep -x TextEdit && echo "TextEdit still open"; pkill -x TextEdit
quit; off keys.doubleTap; on keys.quitHold keys.closeHold; start; closewin; q; hold1 0.2; sleep 1; is "hold: a short press"; hold1 1.2; sleep 1; is "hold: 1.2 s"
q; puppet key cmd+w; sleep 0.8; puppet windows Quitter; quit; off keys.quitHold keys.closeHold; on keys.shiftGuard; start; closewin; q; puppet key cmd+q; sleep 1; is "shift: ⌘Q"; puppet key cmd+shift+q; sleep 1.5; is "shift: ⇧⌘Q"; shot shift; puppet key esc
quit; off keys.shiftGuard
echo "-- a French keyboard: the key named q types a, and the key named a types q"
"$T/bits" layout com.apple.keylayout.French; q; puppet key q; sleep 0.5; AXAPP=Quitter puppet find "text of" | head -2; AXAPP=Quitter puppet ax | grep AXTextArea | head -2
puppet key cmd+a; sleep 1; is "French, no option: ⌘Q"; on keys.doubleTap; start; closewin; q; puppet key cmd+q; sleep 0.25; shot french-select-all; sleep 0.6; puppet key delete; sleep 0.4; AXAPP=Quitter puppet ax | grep AXTextArea | head -2; puppet key cmd+a; sleep 1; is "French, twice: ⌘Q once"
quit; "$T/bits" layout com.apple.keylayout.US; off keys.doubleTap; pkill -x Quitter

section "6 the pointer"
on mouse.autoHide; defaults write $D mouse.autoHideAfter -float 2; puppet windows "Window Server" | grep -i cursor; start; closewin; puppet move 700 400; sleep 4; echo "at rest:"; puppet windows "Window Server" | grep -i cursor; "$T/bits" cursor; guard 10 screencapture -C -x "$OUT/pointer-rest.png"; puppet move 720 420; sleep 0.6; echo moved; puppet windows "Window Server" | grep -i cursor; "$T/bits" cursor; sleep 4; "$T/bits" cursor; force; sleep 1; echo "after kill -9"; "$T/bits" cursor; puppet windows "Window Server" | grep -i cursor; off mouse.autoHide

section "7 apps left unused, with work that is not saved"
defaults write $D apps.autoQuitRules '[{"id":"1","bundle":"com.apple.TextEdit","name":"TextEdit","minutes":1,"hide":false},{"id":"2","bundle":"com.probe.quitter","name":"Quitter","minutes":1,"hide":false}]'; on apps.autoQuit
start; closewin; q; open -a TextEdit; sleep 2.5; puppet key esc; sleep 0.5; puppet key cmd+n; sleep 1; puppet type "not saved anywhere"; sleep 1; shot textedit-unsaved; open -a Finder; date +%T
for i in $(seq 1 9); do sleep 15; echo "$(date +%T) TextEdit $(pgrep -x TextEdit) Quitter $(pgrep -x Quitter)"; done; shot unused; AXAPP=TextEdit guard 10 puppet ax | head -20
AXAPP=TextEdit guard 10 puppet find 'not saved' | head -3; quit; off apps.autoQuit apps.autoQuitRules; pkill -x TextEdit

section "8 updates"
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
B=$(command -v brew); export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1
if [ -n "$B" ]; then brew list --cask --versions | head -20; brew tap-new probe/local --no-git >/dev/null 2>&1; R=$(brew --repository)/Library/Taps/probe/homebrew-local; mkdir -p "$R/Casks"
  for n in BrewPlain BrewAuto; do mkapp "$T/z/$n.app" "com.probe.$n" 1.0; (cd "$T/z" && ditto -ck --keepParent "$n.app" "$W/$n.zip"); done
  cask() { echo "cask \"$1\" do
  version \"$3\"
  sha256 :no_check
  url \"file://$W/$2.zip\"
  name \"$2\"
  desc \"Probe\"
  homepage \"https://localhost/\"
  $4
  app \"$2.app\"
end" > "$R/Casks/$1.rb"; }
  cask brewplain BrewPlain 1.0 ""; cask brewauto BrewAuto 1.0 "auto_updates true"; brew trust probe/local >/dev/null 2>&1; guard 120 brew install --cask probe/local/brewplain probe/local/brewauto 2>&1 | tail -6; cask brewplain BrewPlain 2.0 ""; cask brewauto BrewAuto 2.0 "auto_updates true"
  echo "-- brew outdated"; brew outdated --cask --json=v2 | jq -c '.casks[]|[.name,.installed_versions,.current_version]'; echo "-- brew outdated --greedy"; brew outdated --cask --greedy --json=v2 | jq -c '.casks[]|[.name,.installed_versions,.current_version]'; fi
guard 200 "$P" --updates-check; cat "$T/web.log" | grep GET | head -20
start; apps_open; tap 'AXButton desc="Updates' 1 2; waitfor 'Every app is up to date|[0-9]+ updates?"' 90; shot updates; detail | grep -A60 -i "update" | head -60
echo "-- the server is gone and every check fails"; kill $WEB; for n in FeedBeta FeedRc; do rm -rf /Applications/$n.app; done; for n in brewplain brewauto; do guard 60 brew uninstall --cask $n >/dev/null 2>&1; done; tap 'AXButton desc="Check Again"' 1 3; sleep 20; shot updates-no-server; detail | grep -A20 -i "update" | head -30
section "end"
cpu; crashes; head -30 "$OUT/perch-err.log"; quit
