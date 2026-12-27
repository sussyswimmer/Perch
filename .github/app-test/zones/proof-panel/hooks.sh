section "4 the hooks of Claude Code"
for i in $(seq 1 60); do grep -q ^done /tmp/npm.txt && break; sleep 1; done; tail -3 /tmp/npm.txt; which claude; claude --version
echo '{"session_id":"a","tool_response":{"x":null}}' | /usr/bin/plutil -extract session_id raw -o - -; echo
S=~/.claude/settings.json; T=~/dotfiles/claude.json; H="$SUP/claude-hook.sh"; mkdir -p ~/.claude ~/dotfiles; rm -f "$S" "$SUP/Claude"/*
cat > "$T" <<'J'
{
  "model": "opus",
  "zeta": 0.1,
  "big": 12345678901234567890,
  "permissions": { "defaultMode": "default", "ask": ["Bash"], "allow": ["WebFetch"], "deny": [] },
  "hooks": {
    "Stop": [ { "matcher": "", "hooks": [ { "type": "command", "command": "true" } ] } ],
    "PreToolUse": [ { "matcher": "Read", "hooks": [ { "type": "command", "command": "echo \"é/slash\"", "timeout": 5 } ] } ]
  },
  "alpha": "last"
}
J
chmod 600 "$T"; cp -p "$T" /tmp/before.json; ln -s "$T" "$S"
says() { puppet find "$1" --exact; }
add() { puppet axpress "$1" --exact --role AXButton >/dev/null || echo "no button $1"; until_ 20 says "${2:-Hooks added. New sessions only.}" || fail "Perch does not say '${2:-Hooks added.}'"; }
closewin; settings Panel; for i in 1 2 3; do puppet scroll 1100 700 -900; sleep 0.2; done; add "Add the Hooks"; shot hooks-added
check "the settings are still a link" test -L "$S"; is "the mode of the file" "$(stat -f %Lp "$T")" 600; is "the hooks" "$(python3 $Z/hooks.py list "$T" | xargs)" "8 Interrupt/done Notification/notify PostToolUse/resume PostToolUseFailure/resume SessionEnd/end Stop/done StopFailure/done UserPromptSubmit/working"
check "the copy is the file as it was" cmp ~/.claude/settings.json.before-perch /tmp/before.json; diff /tmp/before.json "$T"; ls -la ~/.claude ~/dotfiles

echo "--- a session of the real Claude Code, its answers from a stand-in on this Mac"
K=test-key-for-the-stand-in; mkdir -p ~/bird-project; [ -f ~/.claude.json ] && mv ~/.claude.json /tmp/
python3 -c "import json,sys; json.dump({'hasCompletedOnboarding': True, 'theme': 'dark', 'customApiKeyResponses': {'approved': ['$K'[-20:]], 'rejected': []}, 'projects': {'$HOME/bird-project': {'hasTrustDialogAccepted': True, 'hasCompletedProjectOnboarding': True}}}, open('$HOME/.claude.json', 'w'))"
python3 $Z/talk.py 8931 "$OUT/talk.log" > /tmp/talk.err 2>&1 & TALK=$!
rm -f /tmp/cc; mkfifo /tmp/cc
TERM=xterm-256color TERM_PROGRAM=Apple_Terminal ANTHROPIC_BASE_URL=http://127.0.0.1:8931 ANTHROPIC_API_KEY=$K DISABLE_AUTOUPDATER=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 python3 $Z/session.py /tmp/cc "$OUT/terminal.log" ~/bird-project > /tmp/session.err 2>&1 & SESSION=$!
tell() { guard 4 sh -c 'echo "$0" > /tmp/cc' "$1" || echo "the session does not listen"; }
state() { cat "$SUP/Claude"/*.json 2>/dev/null | grep -o '"state":"[a-z]*"' | cut -d'"' -f4 | tr '\n' ' ' | xargs; }
isstate() { [ "$(state)" = "$1" ]; }
mark() { until_ "$2" isstate "$1" && pass "$3: ${1:-no row}" || fail "$3: wanted [${1:-no row}], it is [$(state)]"; }
closewin; back; away; until_ 30 grep -qa "for agents\|/effort\|shift+tab" "$OUT/terminal.log" || note "no prompt seen"; sleep 3; tell "type please next please stall"; mark working 8 "a turn begins"; sleep 0.8; panel mark-working; cat "$SUP/Claude"/*.json
tell "key esc"; mark done 8 "Escape in Claude Code"; sleep 0.8; panel mark-stopped
tell "type please next please tool"; mark permission 25 "a tool asks"; sleep 0.8; panel mark-permission; hoverpill; tab Now; panel now-permission; puppet find "bird-project"; away
tell "key 1"; mark working 15 "the permission was given and the tool ran"; panel mark-after-permission; mark done 15 "the turn ends"
tell "type please next please break"; sleep 1; mark done 12 "a turn that an error ends"; tail -2 "$OUT/talk.log"; hoverpill; tab Now; panel now-done; away
tell quit; mark "" 12 "the session ends"; sleep 1; panel mark-ended; ls "$SUP/Claude"; kill $SESSION 2>/dev/null
guard 25 script -q "$OUT/doctor.txt" claude doctor < /dev/null > /dev/null 2>&1; sed $'s/\x1b\\[[0-9;?]*[a-zA-Z]//g' "$OUT/doctor.txt" | tr -d '\r' | grep -v '^ *$' | head -30

echo "--- taking them out"
printf '{"session_id":"left-1","cwd":"/tmp/project"}' | "$H" working; mark working 3 "a session is open while the hooks go"; closewin; settings Panel; add "Remove the Hooks" "Hooks removed"; closewin; away; sleep 1; panel mark-after-removing
check "the settings are what they were, letter for letter" cmp "$T" /tmp/before.json; check "still a link" test -L "$S"; is "the mode" "$(stat -f %Lp "$T")" 600; check "the copy is unchanged" cmp ~/.claude/settings.json.before-perch /tmp/before.json; is "sessions left" "$(ls "$SUP/Claude" | wc -l | xargs)" 0
printf '{"session_id":"left-1","cwd":"/tmp/project"}' | "$H" working; is "a session that still calls the script writes" "$(ls "$SUP/Claude" | wc -l | xargs)" 0

echo "--- the three hooks of 0.19.0, and other versions of Claude Code"
python3 $Z/hooks.py old "$T" "$H"; python3 $Z/hooks.py list "$T"; settings Panel; sleep 0.5; yes_ "an earlier Perch's hooks: Update the Hooks is offered" says "Update the Hooks"; shot hooks-update; add "Update the Hooks"; python3 $Z/hooks.py list "$T"; no_ "the button goes once they are new" says "Update the Hooks"; ls ~/.claude | grep before
mkdir -p ~/.local/bin; [ -e ~/.local/bin/claude ] && mv ~/.local/bin/claude /tmp/claude-real
for v in none 2.1.40 2.1.50 2.1.100 2.1.335; do
  if [ $v = none ]; then printf '#!/bin/sh\nexit 127\n' > ~/.local/bin/claude; else printf '#!/bin/sh\necho "%s (Claude Code)"\n' $v > ~/.local/bin/claude; fi; chmod 755 ~/.local/bin/claude
  puppet axpress "Remove the Hooks" --exact --role AXButton >/dev/null; until_ 6 says "Hooks removed" >/dev/null; puppet axpress "Add the Hooks" --exact --role AXButton >/dev/null; until_ 20 says "Hooks added. New sessions only." >/dev/null || fail "$v: not added"; echo "$v: $(python3 $Z/hooks.py list "$T")"
done
rm -f ~/.local/bin/claude; [ -e /tmp/claude-real ] && mv /tmp/claude-real ~/.local/bin/claude; puppet axpress "Remove the Hooks" --exact --role AXButton >/dev/null; sleep 1; closewin; kill $TALK 2>/dev/null; rm -f "$S"
