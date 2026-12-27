section "4b hooks an earlier Perch left, found at the start"
S=~/.claude/settings.json; H="$SUP/claude-hook.sh"; mkdir -p ~/.claude ~/.local/bin; says() { puppet find "$1" --exact; }
two() { python3 $Z/hooks.py list "$S"; }
closewin; quit; rm -f "$S" ~/.claude/settings.json.before-perch*; echo '{ "model": "opus", "hooks": {} }' > "$S"; printf '#!/bin/sh\necho "2.1.358 (Claude Code)"\n' > ~/.local/bin/claude; chmod 755 ~/.local/bin/claude
[ -f "$H" ] || printf '#!/bin/sh\nexit 0\n' > "$H"; python3 $Z/hooks.py old "$S" "$H"; echo "   before: $(two)"
start; closewin; settings Panel; for i in 1 2 3; do puppet scroll 1100 700 -900; sleep 0.2; done; yes_ "Update the Hooks is offered" says "Update the Hooks"; yes_ "and Remove the Hooks beside it" says "Remove the Hooks"; shot hooks-update-start
puppet axpress "Update the Hooks" --exact --role AXButton >/dev/null; until_ 20 says "Hooks added. New sessions only." || fail "nothing says that they were added"; is "the hooks after the update" "$(two | xargs)" "8 Interrupt/done Notification/notify PostToolUse/resume PostToolUseFailure/resume SessionEnd/end Stop/done StopFailure/done UserPromptSubmit/working"
sleep 0.4; no_ "the button is gone" says "Update the Hooks"; shot hooks-updated; ls -la ~/.claude
printf '#!/bin/sh\nexit 127\n' > ~/.local/bin/claude; puppet axpress "Remove the Hooks" --exact --role AXButton >/dev/null; until_ 6 says "Hooks removed" || fail "not removed"; echo "   removed: $(two)"
puppet axpress "Add the Hooks" --exact --role AXButton >/dev/null; until_ 20 says "Hooks added. New sessions only." || fail "without a version: not added"; is "with a Claude Code that does not tell its version" "$(two | xargs)" "5 Notification/notify PostToolUse/resume SessionEnd/end Stop/done UserPromptSubmit/working"
puppet axpress "Remove the Hooks" --exact --role AXButton >/dev/null; sleep 1; closewin; rm -f ~/.local/bin/claude "$S"
section "2b forty random characters copied by themselves"
back; python3 - <<'P'
import random, string
a = string.ascii_letters + string.digits + "+/"; out = []; r = random.Random(7)
while len(out) < 12:
    s = "".join(r.choice(a) for _ in range(40))
    if "+" in s or "/" in s: out.append(s)
open("/tmp/forty.txt", "w").write("\n".join(out) + "\n")
P
nt text "forty begins"; sleep 1.2; while IFS= read -r t; do nt text "$t" >/dev/null; sleep 0.9; done < /tmp/forty.txt; nt text "forty ends"; sleep 1.4
python3 - "$IDX" "$SUP/Clips" <<'P'
import json, sys
t = [c.get("text") or "" for c in json.load(open(sys.argv[1]))["clips"]]; f = open("/tmp/forty.txt").read().split(); bad = [i for i, s in enumerate(f) if s in t]
print("PASS" if not bad and "forty begins" in t and "forty ends" in t else "FAIL", len(f), "random ones; kept, by number:", bad, "| before and after kept:", "forty begins" in t, "forty ends" in t)
P
