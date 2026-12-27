# app: 25a92782cce9fd265798a94712738dd1e5cee139
# os: macos-15
# minutes: 25
source .github/app-test/zones/proof-panel/common.sh
sudo systemsetup -settimezone America/New_York 2>/dev/null; date
( npm install -g @anthropic-ai/claude-code; echo "done $?" ) > /tmp/npm.txt 2>&1 &
grep -c . app/warnings.txt; start; shot started; closewin; textedit; W
for part in history keys hooks escape downloads clips shelf calendar; do source $Z/$part.sh; alive || { fail "Perch is not running after $part"; start; closewin; back; }; done
crashes; tail -5 "$OUT/perch-err.log"
