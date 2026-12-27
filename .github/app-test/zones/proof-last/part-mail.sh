# Temporary: Mail with an account on this Mac's own test server: the list of messages, a new message, the search field.
section "Mail: a server and an account"
M=com.apple.mail
( cd "$W" && python3 -m venv venv && venv/bin/pip install -q pymap aiosmtpd 2>&1 | grep -i error
printf '[req]\ndistinguished_name=n\nx509_extensions=x\nprompt=no\n[n]\nCN=mail.test\n[x]\nsubjectAltName=DNS:mail.test,DNS:imap.mail.test,DNS:smtp.mail.test,DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\nbasicConstraints=critical,CA:TRUE\n' > cert.cnf
openssl req -x509 -newkey rsa:2048 -nodes -days 300 -keyout k.pem -out c.pem -config cert.cnf 2>&1 | grep -i error )
echo "127.0.0.1 mail.test imap.mail.test smtp.mail.test" | sudo tee -a /etc/hosts > /dev/null
sudo security authorizationdb write com.apple.trust-settings.admin allow 2>/dev/null; sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$W/c.pem"; echo "trusted: $?"
( cd "$W" && exec sudo venv/bin/pymap --port 143 --cert c.pem --key k.pem dict --demo-data --demo-user anna@mail.test --demo-password demopass > "$OUT/imap.txt" 2>&1 ) & ( cd "$W" && exec sudo venv/bin/python -u "$PWD0/$Z0/post.py" c.pem k.pem > "$OUT/smtp.txt" 2>&1 ) &
sleep 4; cat "$OUT/imap.txt" "$OUT/smtp.txt" | tail -4; nc -z 127.0.0.1 143 && nc -z 127.0.0.1 993 && nc -z 127.0.0.1 587 && echo "the mail server answers"
mpress() { AXAPP=$M guard 12 puppet axpress "$@" 2>&1 | tail -1 | cut -c1-150; }
mlook() { guard 25 puppet ax $M 14 > "$W/look.txt"; grep -q AXSheet "$W/look.txt" && { sed -n '/AXSheet/,$p' "$W/look.txt" > "$W/look2.txt"; mv "$W/look2.txt" "$W/look.txt"; }; grep -vE "AXMenu" "$W/look.txt" | grep -E "AX(Window|Sheet|Button|RadioButton|TextField|SecureTextField|PopUpButton|CheckBox|StaticText|Table|Outline|Dialog)" | cut -c1-170 | head -"${1:-40}"; }
# fill N TEXT : the Nth field of the sheet
fill() { local c; c=$(see fields $M | sed -n "$1p"); echo "  field $1: ${c:0:120}"; [ -n "$c" ] || return 1; puppet click $(echo "$c" | awk '{print $4, $5}') 2; sleep 0.2; puppet key cmd+a; puppet type "$2"; sleep 0.2; }
defaults write com.apple.mail SuppressDeliveryFailure -bool true 2>/dev/null
open -a Mail; for i in 1 2 3 4 5 6; do sleep 2; [ -n "$(mlook 3)" ] && break; done; sleep 2; shot mail-first; mlook 30
AXAPP=$M puppet clickon "Other Mail Account" | tail -1 | cut -c1-140; sleep 0.8; mpress Continue --exact; sleep 2.5; shot mail-other; mlook 24; see fields $M | cut -c1-160
fill 1 "Anna Test"; fill 2 "anna@mail.test"; fill 3 "demopass"; shot mail-filled; mpress "Sign In" --exact; sleep 9; shot mail-signed; mlook 40; see fields $M | cut -c1-150
for round in 1 2 3; do
  if see fields $M | grep -qiE "incoming|imap|server" || [ "$(see fields $M | grep -c .)" -ge 5 ]; then
    echo "-- the servers, round $round"; n=0; see fields $M > "$W/fields.txt"
    while read -r l; do n=$((n+1)); case "$(low "$l")" in *incoming*|*imap*) fill $n imap.mail.test ;; *outgoing*|*smtp*) fill $n smtp.mail.test ;; *"user name"*) fill $n anna@mail.test ;; esac; done < "$W/fields.txt"
    grep -qiE "incoming|imap" "$W/fields.txt" || { fill $((n-1)) imap.mail.test; fill $n smtp.mail.test; fill 2 anna@mail.test; }
    shot "mail-servers-$round"; mpress "Sign In" --exact; mpress "Next" --exact; sleep 9; shot "mail-after-$round"; mlook 30
  fi
  for b in Continue Connect Done "Don’t protect Mail activity" "Skip"; do AXAPP=$M puppet count "$b" --exact --role AXButton 2>/dev/null | grep -qv '^0$' && { echo "-- $b"; mpress "$b" --exact; sleep 3; }; done
  AXAPP=$M puppet find "Random question" > /dev/null 2>&1 && break
done
mpress "Don’t protect"; mpress Continue --exact; sleep 4; shot mail-inbox; mlook 40; tail -3 "$OUT/smtp.txt"
if AXAPP=$M puppet find "Random question" > "$W/found.txt" 2>&1; then
  section "Mail: words that are spoken"
  hand frame Mail 200 60 1300 900; sleep 1; AXAPP=$M puppet clickon "Random question" | tail -1 | cut -c1-140; sleep 1; shot mail-list; copied "Mail with a message chosen in the list" saddle "front=Mail owner=Mail .*takes=0"
  puppet key opt+cmd+f; sleep 1; typed "Mail's search field" pumpkin "front=Mail .*role=AXTextField" "see focus"; puppet key esc esc; sleep 0.5
  puppet key cmd+n; sleep 2.5; see fields $M | cut -c1-150 | head -8; echo "  a new message: $(see focus)"; typed "the first line of a new message in Mail" trumpet "front=Mail .*role=AX(Text|Combo)" "see focus"
  puppet key tab tab tab; sleep 0.5; FOC=$(see focus); echo "  after three tabs: $FOC"; typed "the text of a new message in Mail" rabbit "front=Mail .*role=AX(TextArea|WebArea|Group)" 'see focus; guard 15 puppet ax com.apple.mail 24 | grep -i rabbit | head -2'; shot mail-new
else note "Mail did not take the account, so its list could not be tested"; fi
pkill -x Mail
