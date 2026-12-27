# app: 0.19.0
# os: macos-26
# minutes: 40
Z=.github/app-test/zones/settings
export OUT
swiftc -O $Z/walk.swift -o bin/walk 2>&1 | grep -A4 error:
walk() { guard "${LIMIT:-600}" bin/walk "$@"; }
dockstate() { for k in autohide autohide-delay orientation; do echo "  Dock $k: $(defaults read com.apple.dock $k 2>&1 | tail -1 | cut -c1-70)"; done; echo "  Perch: $(defaults read $D 2>/dev/null | tr -d '\n' | tr -s ' ' | cut -c1-1500)"; }
wins() { puppet windows Perch | sed 's/^/  /'; }

head_of() { puppet ax $D 14 | grep AXHeading | head -1 | sed -E 's/.*desc="([^"]*)".*/\1/'; }
section "the film, moving"
defaults write com.apple.universalaccess reduceMotion -bool false; defaults read com.apple.universalaccess reduceMotion; killall cfprefsd; sleep 1
open -a /Applications/Perch.app --stdout "$OUT/perch-out.log" --stderr "$OUT/perch-err.log"; T=$(date +%s)
for i in $(seq 1 16); do sleep 0.45; shot film-$i >/dev/null; puppet windows Perch | grep -q Welcome && { echo "first steps after $(( $(date +%s)-T )) s, shot $i"; break; }; done
puppet key esc; sleep 0.5; echo "esc on the steps:"; wins; puppet key cmd+w; sleep 0.5; echo "cmd+w on the steps:"; wins | grep Welcome; puppet click 666 175; sleep 0.8
section "keys of the settings window"
settings General; W=$(puppet windows Perch | grep "Perch Settings" | sed -E 's/.*\[(-?[0-9]+),(-?[0-9]+) .*/\1 \2/'); set -- $W; puppet click $(($1+500)) $(($2+20)); sleep 0.3; puppet front
for n in 1 2 3 4 5 6 7 8 9; do puppet key cmd+$n; sleep 0.6; echo "cmd+$n: $(head_of)"; done; shot cmd9
puppet key "cmd+["; sleep 0.5; echo "cmd+[: $(head_of)"; puppet key "cmd+]"; sleep 0.5; echo "cmd+]: $(head_of)"
puppet key cmd+f; sleep 0.3; puppet type "gap"; sleep 0.8; shot search-gap; puppet key down; sleep 0.4; echo "down in the results: $(head_of)"; puppet key return; sleep 0.6; echo "return on gap: $(head_of)"; shot search-gap-return; puppet key esc; sleep 0.5; shot search-esc
puppet key cmd+q; sleep 1; alive && echo "cmd+q: still runs"; wins | grep -c "Perch Settings"; puppet key cmd+h; sleep 0.8; echo "cmd+h: $(wins | grep -c 'Perch Settings')"; open -a Perch; sleep 1
puppet key cmd+m; sleep 1.2; echo "cmd+m: $(wins | grep -c 'Perch Settings')"; open -a Perch; sleep 1.2; echo "opened again: $(wins | grep -c 'Perch Settings')"
puppet key cmd+w; sleep 0.8; echo "cmd+w: $(wins | grep -c 'Perch Settings')"
settings General; puppet key cmd+f; puppet key tab; for i in 1 2 3; do puppet key down; sleep 0.4; echo "down: $(head_of)"; done
section "Tab, as macOS comes"
walk tabs 6 tab
section "Tab with keyboard navigation on"
defaults write -g AppleKeyboardUIMode -int 2; quit; start; settings General; shot tab-0; walk tabs 60 tab; shot tab-60
puppet key space; sleep 0.6; shot tab-space; walk tabs 12 tab; quit; defaults delete -g AppleKeyboardUIMode; start
section "search"
walk one Launcher "Use the launcher"; walk one Screenshots "Use Perch for screenshots"; walk one Swoop Swoop
LIMIT=900 walk search update license "What's New" film "restart" snap sound weather zzzz wallpaper "dark" "wifi" "password" "ctrl" "command tab" "login" "startup" "quit" "auto hide" "autohide" "size" "language" "reset"
section "a dock and the keyboard"
quit; start; closewin; puppet ax $D 6 | grep -E "AXButton|AXImage" | head -40 > "$OUT/dock-ax.txt"; grep -vE 'desc=|"' "$OUT/dock-ax.txt" | head
section "quit, again and again"
dk() { echo "$(defaults read com.apple.dock autohide 2>/dev/null || echo -)/$(defaults read com.apple.dock autohide-delay 2>/dev/null || echo -)/$(defaults read com.apple.dock orientation 2>/dev/null || echo -) saved=$(defaults read $D nativeDock.saved 2>/dev/null || echo -) autohide=$(defaults read $D nativeDock.autohide 2>/dev/null || echo -)"; }
sleep 3; quit; sleep 5; echo "before: $(dk)"
for i in $(seq 1 16); do start >/dev/null; sleep 21.$((RANDOM % 90 + 10)); quit; A=$(dk); sleep 5; B=$(dk); echo "$i after quit: $A | 5 s later: $B"; case "$B" in *saved=1*) echo "LEFT OVER in round $i"; shot left-over; start >/dev/null; sleep 6; quit; sleep 5; echo "   one more start and quit: $(dk)"; shot left-over-2; break;; esac; done
section "end"
crashes; tail -5 "$OUT/perch-err.log"
