# The Updates tab, with a server of made-up feeds, and without it.
section "D1 what the Updates tab offers"
W="$T/web"; mkdir -p "$W"; cat > "$T/ssl.cnf" <<'E'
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
E
openssl req -x509 -newkey rsa:2048 -nodes -days 90 -keyout "$T/key.pem" -out "$T/cert.pem" -config "$T/ssl.cnf" 2>/dev/null
sudo security authorizationdb write com.apple.trust-settings.admin allow >/dev/null 2>&1; guard 30 sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$T/cert.pem"
cat > "$T/serve.py" <<'E'
import http.server, ssl, sys, os
os.chdir(sys.argv[1])
s = http.server.ThreadingHTTPServer(("127.0.0.1", 8443), http.server.SimpleHTTPRequestHandler)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(sys.argv[2], sys.argv[3]); s.socket = c.wrap_socket(s.socket, server_side=True); s.serve_forever()
E
python3 -u "$T/serve.py" "$W" "$T/cert.pem" "$T/key.pem" > "$T/web.log" 2>&1 & WEB=$!; sleep 2
feed() { echo "<rss xmlns:sparkle=\"http://www.andymatuschak.org/xml-namespaces/sparkle\"><channel>$2</channel></rss>" > "$W/$1.xml"; }
item() { echo "<item>${4:-}<enclosure url=\"https://localhost:8443/x.zip\" sparkle:version=\"$1\" sparkle:shortVersionString=\"$2\" sparkle:edSignature=\"d3Jvbmc=\" $3/></item>"; }
min() { echo "<sparkle:minimumSystemVersion>$1</sparkle:minimumSystemVersion>"; }
app() { mkapp "/Applications/$1.app" "com.probe.$(echo "$1" | tr A-Z a-z)" "$2" "<key>SUFeedURL</key><string>https://localhost:8443/$1.xml</string>"; }
OS=$(sw_vers -productVersion | cut -d. -f1)
# offered
app FeedNew 1.0; feed FeedNew "$(item 2.0 2.0)"; app FeedFinal 1.0b2; feed FeedFinal "$(item 1.0 1.0)"; app FeedBetaNew 2.0b1; feed FeedBetaNew "$(item 2.0b3 2.0b3)"
app FeedMinHere 1.0; feed FeedMinHere "$(item 2.0 2.0 '' "$(min $OS.0)")"; app FeedTwo 1.0; feed FeedTwo "$(item 3.0 3.0 '' "$(min 99.0)")$(item 2.0 2.0 '' "$(min 14.0)")"
# not offered
app FeedOlder 3.0; feed FeedOlder "$(item 2.0 2.0)"; app FeedSame 1.0; feed FeedSame "$(item 1.0 1.0)"; app FeedBeta 1.0; feed FeedBeta "$(item 1.0b2 1.0b2)$(item 2.0b1 2.0b1)"; app FeedRc 2.0; feed FeedRc "$(item 2.1-rc1 2.1-rc1)"
app FeedWindows 1.0; feed FeedWindows "$(item 1.0 1.0)$(item 9.0 9.0 'sparkle:os="windows"')"; app FeedMin99 1.0; feed FeedMin99 "$(item 2.0 2.0 '' "$(min 99.0)")"; app FeedMinNext 1.0; feed FeedMinNext "$(item 2.0 2.0 '' "$(min $((OS+1)).0)")"; app FeedMax 1.0; feed FeedMax "$(item 2.0 2.0 '' '<sparkle:maximumSystemVersion>13.0</sparkle:maximumSystemVersion>')"
# no answer
app FeedBroken 1.0; echo '<rss><channel><item>' > "$W/FeedBroken.xml"; app FeedGone 1.0
curl -s -o /dev/null -w "curl says %{http_code}\n" --cacert "$T/cert.pem" https://localhost:8443/FeedNew.xml; : > "$T/web.log"
over() { local i; for i in $(seq 1 60); do dump > "$T/page.txt"; if grep -qi 'value="checking' "$T/page.txt"; then sleep 1; continue; fi; grep -qE 'desc="Check Again"' "$T/page.txt" && grep -qiE 'value="checked ' "$T/page.txt" && break; sleep 1; done; sleep 1; dump > "$T/page.txt"; grep AXStaticText "$T/page.txt" | sed -E 's/^ *//; s/ \[.*//' > "$OUT/$1.txt"; grep -iE 'Feed|up to date|checked|online|updates' "$OUT/$1.txt" | tr '\n' ' '; echo; shot "$1"; }
start; cleaner; only; apps_open; tap 'AXButton desc="Updates' 1 3; over updates-on
try "the feeds"; did "the server was asked for each" eq "$(grep -oE 'GET /Feed[A-Za-z0-9]+' "$T/web.log" | sort -u | grep -c .)" 15
for n in FeedNew FeedFinal FeedBetaNew FeedMinHere FeedTwo; do saw "$n is offered" grep -q "\"$n\"" "$OUT/updates-on.txt"; done
for n in FeedOlder FeedSame FeedBeta FeedRc FeedWindows FeedMin99 FeedMinNext FeedMax; do saw "$n is not" not grep -q "\"$n\"" "$OUT/updates-on.txt"; done
saw "those without an answer are counted" grep -qiE '[0-9]+ apps? could not be checked' "$OUT/updates-on.txt"
guard 120 "$P" --updates-check 2>&1 | tee "$OUT/updates-check.txt" | tail -4; try "the check that comes with the app"; saw "it passes" grep -q '^PASS' "$OUT/updates-check.txt"

section "D2 no answer at all"
kill $WEB; sleep 1; try "the server is gone"; had "nothing answers" not curl -s -m 5 --cacert "$T/cert.pem" https://localhost:8443/FeedNew.xml; tap 'AXButton desc="Check Again"' 1 3; over updates-off
did "it looked again" grep -qi 'checked' "$OUT/updates-off.txt"; did "and found none" not grep -q '"FeedNew"' "$OUT/updates-off.txt"; saw "Perch does not say that all is up to date" not grep -q 'Every app is up to date' "$OUT/updates-off.txt"; saw "Perch says that apps could not be checked" grep -qiE 'could (not )?be checked' "$OUT/updates-off.txt"
quit; rm -rf /Applications/Feed*.app

section "D3 the check of the cleaner that comes with the source"
mkdir -p src/build; [ -e src/build/Perch.app ] || ln -s /Applications/Perch.app src/build/Perch.app
(cd src && guard 200 bash Scripts/make-cleanup-fixture.sh --check) > "$OUT/fixture.txt" 2>&1; tail -12 "$OUT/fixture.txt" | cut -c1-400; try "the made-up home"; saw "it passes" grep -q '^PASS' "$OUT/fixture.txt"
