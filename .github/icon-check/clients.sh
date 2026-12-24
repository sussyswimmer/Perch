#!/bin/bash
# The real clients, with the settings Perch has just written for them.
binary="$1"
echo "--- ~/.codex/config.toml"; cat ~/.codex/config.toml; ls -la ~/.codex
echo "--- codex mcp list"; codex mcp list 2>&1 | head -20
mkdir -p /tmp/asking && cd /tmp/asking
python3 - "$(pwd -P)" <<'E'
import json,os,sys
p=os.path.expanduser('~/.claude.json'); d=json.load(open(p))
d.setdefault('projects',{}).setdefault(sys.argv[1],{})['hasTrustDialogAccepted']=True
json.dump(d,open(p,'w'),indent=2)
E
echo "--- claude mcp list"; claude mcp list 2>&1 | head -20 | tee /tmp/claude-list
echo "--- claude mcp get perch"; claude mcp get perch 2>&1 | head -20
echo "--- inspector"; (cd /tmp && npx -y @modelcontextprotocol/inspector --cli "$binary" --mcp --method tools/list 2>&1 | head -c 600); echo
(cd /tmp && npx -y @modelcontextprotocol/inspector --cli "$binary" --mcp --method tools/call --tool-name get_app_icon --tool-arg app=Finder 2>&1 | head -c 400); echo
codex mcp list 2>&1 | grep -q perch && grep -q "perch.*Connected" /tmp/claude-list
