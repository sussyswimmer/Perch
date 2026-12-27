# Temporary: shared by the parts of this zone.
export LC_ALL=en_US.UTF-8
Z=.github/app-test/zones/proof-panel
swiftc -O $Z/nt.swift -o bin/nt 2>&1 | grep -A4 error:
USR="$HOME/Library/Application Support/com.apple.TCC/TCC.db"; SYS="/Library/Application Support/com.apple.TCC/TCC.db"
C="service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified"
{ sudo sqlite3 "$USR" "select distinct client||'|'||client_type from access"; sudo sqlite3 "$SYS" "select distinct client||'|'||client_type from access"; echo "$PWD/bin/nt|1"; echo "/usr/bin/osascript|1"; } 2>/dev/null | sort -u > clients.txt
while IFS='|' read -r who kind; do
  case "$who" in dev.perch*) continue ;; esac
  sudo sqlite3 "$USR" "INSERT OR REPLACE INTO access ($C) VALUES('kTCCServiceCalendar','$who',$kind,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));" 2>/dev/null
  for b in com.apple.iCal com.apple.Music com.apple.TextEdit com.apple.finder com.apple.systemevents com.apple.Terminal; do
    sudo sqlite3 "$USR" "INSERT OR REPLACE INTO access ($C) VALUES('kTCCServiceAppleEvents','$who',$kind,2,3,1,NULL,NULL,0,'$b',NULL,0,$(date +%s));" 2>/dev/null
  done
done < clients.txt
killall tccd 2>/dev/null; sudo killall tccd 2>/dev/null
os() { guard 25 osascript "$@" 2>&1; }
isopen() { puppet find "Open as a window" >/dev/null 2>&1; }
closed() { ! isopen; }
away() { puppet move 330 760; sleep 0.9; }
hoverpill() { puppet move 700 300; puppet move 960 14; sleep 0.9; }
panel() { shot "$1" 540 0 840 260; }
tab() { isopen || hoverpill; puppet clickon "$1" --role AXButton --exact >/dev/null || echo "no tab $1"; sleep 0.7; }
perms() { stat -f '%Sp %N' "$@" 2>&1 | sed "s|$HOME|~|"; }
DOC=0
textedit() { DOC=$((DOC+1)); echo "a document" > /tmp/doc-$RANDOM-$DOC.txt; osascript -e 'tell application "TextEdit" to close every window saving no' >/dev/null 2>&1; open -e /tmp/doc-*-$DOC.txt; sleep 2; os -e 'tell application "TextEdit" to activate'; sleep 0.8; echo "front: $(puppet front)"; }
finder() { os -e 'tell application "Finder" to activate' >/dev/null; sleep 0.6; }
IDX="$SUP/Clips/index.json"
cat > clips.py <<'PY'
import json, sys, collections
try: d = json.load(open(sys.argv[1]))
except Exception as e: print("history unreadable:", e); sys.exit()
c = d["clips"]; print(len(c), "clips", dict(collections.Counter(x["kind"] for x in c)), "starred", sum(bool(x.get("pinned")) for x in c), "folders", d["folders"], "in folders", [x.get("folder") for x in c if x.get("folder")])
for x in c[:int(sys.argv[2]) if len(sys.argv) > 2 else 12]:
    t = x.get("text"); print("  ", x["kind"], "len", len(t) if t is not None else None, repr((t or "")[:46]), [p.split("/")[-1] for p in x.get("paths") or []], x.get("image", ""), (x.get("app") or "").split("/")[-1])
PY
clips() { sleep 1.4; python3 clips.py "$IDX" "${1:-12}"; }

back() { os -e 'tell application "TextEdit" to activate' >/dev/null; sleep 0.6; }
closewin() { nt closeall >/dev/null; sleep 0.6; }
C() { puppet clickon "$1" --exact ${2:+--role $2} >/dev/null || echo "no button $1"; sleep ${3:-0.9}; }
W() { puppet windows Perch | head -${1:-6}; }
# yes_ "what" command... and no_ "what" command... : PASS when the command succeeds, or when it does not
yes_() { check "$@"; }
no_() { local w="$1"; shift; if "$@" >/dev/null 2>&1; then fail "$w"; else pass "$w"; fi; }
# until_ SECONDS command... : waits for the command to succeed, says how long it took
until_() { local s="$1" t; t=$(python3 -c 'import time; print(time.time())'); shift; while :; do "$@" >/dev/null 2>&1 && { python3 -c "import time; print('   after %.1f s' % (time.time() - $t))"; return 0; }; python3 -c "import sys,time; sys.exit(time.time() - $t > $s)" || return 1; sleep 0.2; done; }
is() { if [ "$2" = "$3" ]; then pass "$1: $2"; else fail "$1: wanted [$3] got [$2]"; fi; }
SHELFOUT="$SUP/Shelf Output"
