# app: 0.19.0
# os: macos-26
# minutes: 40
# nogrant
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }
sys() { osascript -e 'tell application "System Events" to tell process "System Settings" to get name of window 1' 2>&1 | head -1; }
ss() { local i; for i in 1 2 3 4 5 6 7 8; do puppet windows "System Settings" | grep -q . && break; sleep 0.5; done; sleep 2; echo "  System Settings shows: $(puppet windows 'System Settings' | head -2 | tr '\n' ' ')"; }
ssquit() { osascript -e 'tell application "System Settings" to quit' >/dev/null 2>&1; sleep 0.8; }
others() { puppet windows | grep -vE '^(Window Server|Dock|Finder|Control Center|Perch) ' | head -6; }
section "a new Mac without any permission"
open -a /Applications/Perch.app --stdout "$OUT/perch-out.log" --stderr "$OUT/perch-err.log"; sleep 4; shot n-1; others; sleep 6; shot n-2; others
for i in $(seq 1 40); do puppet windows Perch | grep -q Welcome && break; sleep 1; done; shot n-steps; others
puppet clickon Continue --role AXButton; sleep 1; puppet clickon Continue --role AXButton; sleep 1; shot n-ready; puppet clickon Done --role AXButton; sleep 1; wins; others; dockstate; shot n-working
puppet clickon Safari --role AXButton; sleep 3; puppet front; AXAPP=Safari puppet key cmd+q; sleep 1; pkill -x Safari
puppet move 960 4; sleep 1.5; shot n-notch; puppet move 300 500; sleep 1; others
section "what the panes say"
LIMIT=500 walk pictures General Behavior "Now Playing" Clipboard Windows Launcher Dictation Swoop Screenshots Finder "Mouse & Keyboard" Sound "Apps & System" Tools Permissions
for p in Behavior "Now Playing" Clipboard Windows Launcher Dictation Swoop Screenshots Finder "Mouse & Keyboard" Sound "Apps & System" Tools Permissions; do echo "[$p] $(grep -iE 'accessib|screen record|allow|permission|full disk|microphone' "$OUT/pane-${p// /_}.txt" | grep -oE '"[^"]*"' | sort -u | head -8 | tr '\n' ' ')"; done
section "the buttons of Permissions"
settings Permissions
for b in "Screen Recording" Accessibility "Full Disk Access" "Downloads, Desktop" Microphone Calendar; do
  settings Permissions; puppet clickon "Allow… $b" --role AXButton >/dev/null 2>&1 || puppet clickon "Open Settings… $b" --role AXButton >/dev/null 2>&1 || puppet clickon "Open Settings…" --exact --role AXButton; sleep 2.5; echo "[$b]"; others; ss; shot "perm-$b"; ssquit; killall UserNotificationCenter universalAccessAuthWarn 2>/dev/null; done
section "switches that need a permission"
walk one Windows "Show windows on ⌘ Tab"; walk one Finder "⌘X cuts files, ⌘V moves them"; walk one Finder "Esc goes up a folder"; walk one Tools "Quit an app when its last window closes"; walk one "Mouse & Keyboard" "Reverse the mouse wheel"
walk one Dictation Dictation; walk one Swoop Swoop; walk one Screenshots "Use Perch for screenshots"; walk one "Apps & System" "Agree to disk image licenses (Experimental)"; walk one Sound "Volume for each app"; walk one Launcher "Use the launcher"; walk one "Now Playing" "Particles follow the real sound"; walk one Clipboard "Keep clipboard history"; walk one Clipboard "Collect new screenshots"; others
section "Continue on the question"
walk one Tools "Green button fills the screen" Continue; sleep 1.5; others; ss; shot asked-access; ssquit; killall UserNotificationCenter universalAccessAuthWarn 2>/dev/null
walk one Finder "Return opens, ⇧Return renames" Continue; sleep 1.5; others; shot asked-access-2; ssquit; killall UserNotificationCenter universalAccessAuthWarn 2>/dev/null
walk one Screenshots "Use Perch for screenshots"; settings Screenshots; shot shots-pane
section "features used without the permission"
puppet key cmd+tab; sleep 1; shot use-cmdtab; puppet hold ropt -- 0.8 left; sleep 1; shot use-ring; settings Screenshots; puppet clickon Area --role AXButton; sleep 1.5; shot use-area; others; puppet key esc
section "the grant comes later"
settings Permissions; shot grant-before; puppet windows Perch | grep Settings
sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceAccessibility','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));"; sudo killall tccd; killall tccd
sleep 6; shot grant-after-6s; settings Windows; sleep 1; shot grant-windows; settings Finder; shot grant-finder; settings Tools; shot grant-tools
section "end"
restart; settings Permissions; shot grant-restart; crashes; quit; dockstate; tail -5 "$OUT/perch-err.log"
