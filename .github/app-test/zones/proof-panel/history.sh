section "1 a damaged clipboard history, and a damaged panel"
closewin; quit; rm -rf "$SUP/Clips"; defaults write $D clips.enabled -bool true; start; closewin; textedit
python3 -c "print('\n'.join('line %06d of a long document' % i for i in range(3000)))" > /tmp/long-doc.txt
nt picture png 300 200; sleep 1.6; nt textfile /tmp/long-doc.txt; sleep 1.6
for i in 1 2 3 4 5 6 7 8; do nt text "worth keeping $i"; sleep 1; done; clips 12; ls -la "$SUP/Clips"; quit
python3 $Z/history.py mark "$IDX"; rm -rf /tmp/good-clips; cp -pR "$SUP/Clips" /tmp/good-clips
echo '[{"id":"d1","kind":"date","size":"compact"}]' > "$SUP/notch.json"
for how in cut40 half video zeros empty; do
  echo "--- $how"; rm -rf "$SUP/Clips"; cp -pR /tmp/good-clips "$SUP/Clips"; find "$SUP/Clips" -type f ! -name index.json -exec touch -t 202601010000 {} \;
  python3 $Z/history.py hurt $how "$IDX"; [ $how = cut40 ] && printf '[{"id":"d1","kind":"date","size":"compact"},{"id":"m1","ki' > "$SUP/notch.json" && cp "$SUP/notch.json" /tmp/bad-notch.json
  start >/dev/null; sleep 1; O=$(python3 $Z/history.py look "$SUP/Clips"); echo "$O"; FAILS=$((FAILS+$(echo "$O" | grep -c ^FAIL)))
  if [ $how = cut40 ]; then ls "$SUP" | grep notch; cmp "$SUP"/notch-unreadable-*.json /tmp/bad-notch.json && pass "the damaged panel layout is set aside as it was" || fail "the damaged panel layout is not kept"; fi
  if [ $how = half ] || [ $how = video ]; then closewin; back; hoverpill; tab Clipboard; panel after-$how; puppet ax Perch 9 | grep -c "worth keeping"; away; fi
  quit
done
echo "--- a whole history with a file nobody names: that one goes, so the clean-up does run"; rm -rf "$SUP/Clips"; cp -pR /tmp/good-clips "$SUP/Clips"; S="$SUP/Clips/$(uuidgen).png"; echo x > "$S"; touch -t 202601010000 "$S"
start >/dev/null; sleep 1; no_ "the stray file is gone" test -f "$S"; closewin; back; clips 3
hoverpill; tab Clipboard; C "line 000000 of a long document" AXButton 0.2; puppet clickon "line 000000" --role AXButton >/dev/null; sleep 0.8; away; pbpaste > /tmp/got.txt; printf %s "$(cat /tmp/long-doc.txt)" > /tmp/want.txt; printf %s "$(cat /tmp/got.txt)" | cmp - /tmp/want.txt && pass "the long text comes back whole after restarts: $(nt length) letters" || fail "long text: $(nt length) letters of $(wc -m < /tmp/long-doc.txt)"; perms "$SUP/Clips"/*.txt
