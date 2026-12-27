section "Connect and Disconnect leave the rest of config.toml alone"
C=~/.codex/config.toml; mkdir -p ~/.codex; defaults write $D icons.enabled -bool true; defaults write $D icons.assistants -bool true
says_() { python3 - "$C" "$P" <<'P'
import sys
try: import tomllib
except ImportError: print("no tomllib"); sys.exit()
try: d=tomllib.load(open(sys.argv[1],"rb"))
except Exception as e: print("not TOML:",e); sys.exit()
m=d.get("mcp_servers",{}); print("servers",{k:v.get("command") for k,v in m.items()},"| perch is this copy:",m.get("perch",{}).get("command")==sys.argv[2],"| notes",repr(d.get("notes")))
P
}
press() { settings General; settings Icons; sleep 1; puppet axpress "$1 ChatGPT and Codex" --exact >/dev/null || puppet ax $D 16 | grep -i "chatgpt\|codex" | head -4; sleep 1.5; puppet ax $D 16 | grep -iE "connected|cannot change|could not" | grep -o '"[^"]*"' | head -3 | tr '\n' ' '; echo; }
cat > /tmp/one.toml <<'T'
model = "gpt-5"
notes = """
Keep this text:
[mcp_servers.perch]
command = "words, not a table"
"""

[mcp_servers.other]
command = "/usr/bin/true"
args = ["a", "b"] # stays
T
cp /tmp/one.toml $C; chmod 600 $C; rm -f $C.before-perch; start >/dev/null; press Connect; shot codex-connected; diff /tmp/one.toml $C; says_
says_ | grep -q "perch is this copy: True" && says_ | grep -q "words, not a table" && says_ | grep -q "'other': '/usr/bin/true'" && pass "Connect: Perch is in, the text and the other server stay" || fail "Connect: $(says_)"
cmp /tmp/one.toml $C.before-perch && pass "config.toml.before-perch is the file from before" || fail "config.toml.before-perch differs"; ls -l $C | cut -c1-10
[ "$(diff /tmp/one.toml $C | grep -c '^<')" = 0 ] && pass "no line of the person's is gone" || fail "lines are gone"
press Disconnect; diff /tmp/one.toml $C && pass "Disconnect: the file is as it was" || { says_; [ "$(diff /tmp/one.toml $C | grep -c '^[<>] *[^ ]')" = 0 ] && pass "Disconnect: only empty lines differ" || fail "Disconnect: the file differs"; }
note "a list in Perch's own table that never ends"
cat > /tmp/two.toml <<'T'
model = "gpt-5"

[mcp_servers.perch]
command = "/old/Perch"
args = ["--mcp"

[mcp_servers.other]
command = "/usr/bin/true"
args = ["a", "b"]

[tools]
web_search = true
T
cp /tmp/two.toml $C; rm -f $C.before-perch; press Connect; cat $C; [ "$(grep -c 'mcp_servers.other\|/usr/bin/true\|^\[tools\]\|web_search' $C)" = 4 ] && pass "the tables below stay" || fail "tables below are gone"; cmp /tmp/two.toml $C.before-perch && pass "and there is a copy" || fail "no copy"; press Disconnect; cat $C; [ "$(grep -c 'mcp_servers.other\|/usr/bin/true\|^\[tools\]\|web_search' $C)" = 4 ] && pass "and stay after Disconnect" || fail "gone after Disconnect"
closewin; rm -rf ~/.codex
