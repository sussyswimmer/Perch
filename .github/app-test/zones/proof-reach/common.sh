# Temporary: shared by the parts of this zone.
Z="$PWD/.github/app-test/zones/proof-reach"
swiftc -O -swift-version 5 "$Z/kit.swift" -o bin/kit 2>&1 | grep -A6 error: | head -60
[ -x bin/kit ] || fail "kit did not build"
swiftc -swift-version 5 "$Z/words.swift" -o bin/words 2>&1 | grep -A6 error: | head -20
osascript() { guard 15 /usr/bin/osascript "$@"; }  # never waits for a question of macOS
SH="$HOME/shots"; mkdir -p "$SH"
overlays() { puppet windows Perch | grep -c "layer 999"; }
newest() { ls -t "$SH"/*.png 2>/dev/null | head -1; }
hud() { puppet count Annotate --exact --role AXButton 2>/dev/null; }
# save NAME: presses Save on the thumbnail and brings the file back as NAME.png
save() {
  local b f i; b=$(ls "$SH" | wc -l)
  puppet axpress Save --exact --role AXButton >/dev/null 2>&1 || { echo "no Save button for $1"; return 1; }
  for i in 1 2 3 4 5 6 7 8 9 10; do [ "$(ls "$SH" | wc -l)" -gt "$b" ] && break; sleep 0.2; done
  [ "$(ls "$SH" | wc -l)" -gt "$b" ] || { echo "nothing saved for $1"; return 1; }
  sleep 0.2; f=$(newest); cp "$f" "$OUT/$1.png"; echo "$1: file \"$(basename "$f")\""
}
# card ARGS: (re)starts the test card
card() { [ -n "${CARD:-}" ] && kill $CARD 2>/dev/null; kit card "$OUT/card.txt" "$@" > /dev/null 2>&1 & CARD=$!; sleep 1.5; cat "$OUT/card.txt"; }
clicks() { grep -c down "$OUT/card.txt"; }
# free LABEL [x y]: does a click reach the app under it, or is something of Perch in the way?
free() {
  local x="${2:-700}" y="${3:-620}" a b; a=$(clicks); puppet click $x $y; sleep 0.3; b=$(clicks)
  if [ "$b" -gt "$a" ]; then pass "$1: a click reaches the app under it"; else fail "$1: a click is taken. $(kit hit $x $y)"; puppet windows Perch; fi
}
apple_keys_off() {
  for k in 28 29 30 31 184; do defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add $k '<dict><key>enabled</key><false/></dict>'; done
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u; sleep 1
}
data() { printf '%s' "$1" | xxd -p | tr -d '\n'; }
