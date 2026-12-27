# app: 0.19.0
# os: macos-26
# minutes: 15
. .github/app-test/zones/calculator/lib.sh
puppet mode 1920 1080
defaults write $D tools.tallyKey -bool true
start; closewin; opencalc
raw() { python3 - "$J" <<'P'
import json,sys
for s in json.load(open(sys.argv[1])): print("   ",repr("\n".join(l["text"] for l in s["lines"])))
P
}
make() { puppet key cmd+n; sleep 0.6; paste "$1"; puppet key cmd+down; puppet key 'cmd+\'; sleep 0.7; puppet type " / 2"; sleep 1.2; }
section "1 a sheet with a reference copied into a new sheet, twice"
for t in "First" "Second"; do
  make "$t"$'\nRent $100\nFood $50\nEach: '; answers; puppet key cmd+a; puppet key cmd+c; sleep 0.4; echo "  other apps get: $(pbpaste | tail -1)"
  puppet key cmd+n; sleep 0.8; puppet key cmd+v; sleep 1.5; echo "  pasted in a new sheet:"; answers; wshot "copied-$t"
done
raw
section "2 one line with a reference cut and put back in the same place"
make $'Third\nRent $100\nFood $50\nEach: '; puppet key shift+cmd+left; puppet key cmd+x; sleep 0.6; puppet key cmd+v; sleep 1; answers
echo "  the referred line and its user cut together and pasted back"; puppet key cmd+down; puppet key shift+up shift+up; puppet key cmd+x; sleep 0.6; puppet key cmd+v; sleep 1.2; answers; wshot block-cut
section "3 the pointer flicked over the answers"
puppet key cmd+n; sleep 0.6; paste $'$10\n$20\n$30\n$40\n$50\n$60'; sleep 1; B=($(bounds)); AX=$((B[0]+B[2]-60)); AY=$((B[1]+66))
for i in 1 2 3; do puppet move $((AX)) $((AY-40)); puppet hoveron "Total" >/dev/null; puppet hoveron "New Sheet" >/dev/null; done; sleep 0.8; wshot flick
puppet move $AX $((AY+29)); sleep 0.2; puppet click $AX $((B[1]+B[3]-20)); sleep 0.6; puppet key esc; puppet move $((B[0]-80)) $((B[1]+200)); sleep 0.8; wshot flick-foot-away
puppet move $AX $((AY+29)); sleep 0.3; puppet key cmd+down; puppet type $'\n$70\n$80'; sleep 1; puppet move $((B[0]-80)) $((B[1]+200)); sleep 0.8; wshot typed-under-pointer-away
section "4 quit right after typing"
opencalc; puppet key cmd+n; sleep 0.6; puppet type $'Quit test\n100 + 1'; quit && echo "quit"; raw | tail -1
section "end"; crashes
