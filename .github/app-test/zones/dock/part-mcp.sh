section "--mcp while assistants are not let in"
quit; note "Perch closed"; guard 60 python3 $Z/mcp.py off; start; closewin; note "Perch open, switch off"; guard 60 python3 $Z/mcp.py off
section "--mcp by hand"
guard 120 python3 $Z/mcp.py talk
section "--mcp with the switch on"
pane "$ICONS"; shot icons-pane; flip "Let assistants change icons"; ls -la "$SUP" | head -40
guard 700 python3 $Z/mcp.py on; cpu; shot after-mcp; ls -la "$SUP/icons" | head -40; defaults read $D customIcons
section "--mcp, the switch goes off while an assistant is connected"
M="${RUNNER_TEMP:-/tmp}/mcp"; rm -f "$M/ready" "$M/go"; guard 60 python3 $Z/mcp.py hold & H=$!; for i in $(seq 1 40); do [ -f "$M/ready" ] && break; sleep 0.25; done; flip "Let assistants change icons"; touch "$M/go"; wait $H
quit; for i in 1 2 3 4; do alive || break; sleep 1; done; pgrep -fl "Perch.*--mcp"
