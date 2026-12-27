# The real cleanup, by clicking.
DOC="$HOME/Documents"
section "B0 things to clean"
put "$DOC/Precious/thesis.txt" "a thesis"; blob "$DOC/Precious/photo.bin" 2000000; put "$DOC/Precious2/letter.txt" "a letter"
blob "$C/ProbeSwap/a.bin" 3000000; blob "$C/ProbeLinks/a.bin" 3000000; ln -s "$DOC/Precious2" "$C/ProbeLinks/link"
blob "$C/ProbeSkip/keep/k.bin" 3000000; blob "$C/ProbeSkip/other/o.bin" 3000000
blob "$DOC/hard.bin" 30000000; mkdir -p "$C/ProbeHard"; ln "$DOC/hard.bin" "$C/ProbeHard/h.bin"; blob "$C/ProbeHard/own.bin" 1000000
blob "$C/ProbeTwoNames/one.bin" 10000000; ln "$C/ProbeTwoNames/one.bin" "$C/ProbeTwoNames/two.bin"
blob "$C/ProbeLocked/big.bin" 40000000; blob "$C/ProbeLocked/small.bin" 2000000; chflags uchg "$C/ProbeLocked/big.bin"
blob "$C/BraveSoftware/Brave-Browser/c.bin" 5000000; blob "$C/com.probe.open/c.bin" 5000000
blob "$C/a \"quote\" and
line/x.bin" 3000000
put "$C/pypoetry/virtualenvs/my-project-py3.12/bin/python"; blob "$C/pypoetry/virtualenvs/my-project-py3.12/lib/site.bin" 4000000
blob "$C/org.R-project.R/R/renv/cache/v5/pkg.bin" 2000000; blob "$C/deno/location_data/abc/local_storage" 1000000; blob "$C/JetBrains/IdeaIC2026.1/LocalHistory/changes.storageData" 1000000; blob "$C/ms-playwright/chromium-1/x.bin" 2000000
blob "$L/Logs/ProbeLog/p.log" 3000000
mkapp "$HOME/Applications/Brave Browser.app" com.brave.Browser; mkapp "$HOME/Applications/ProbeOpen.app" com.probe.open
KEEP=("$DOC/Precious/thesis.txt" "$DOC/Precious/photo.bin" "$DOC/Precious2/letter.txt" "$DOC/hard.bin" "$C/ProbeSkip/keep/k.bin" "$C/BraveSoftware/Brave-Browser/c.bin" "$C/com.probe.open/c.bin" "$C/pypoetry/virtualenvs/my-project-py3.12/bin/python" "$C/org.R-project.R/R/renv/cache/v5/pkg.bin" "$C/deno/location_data/abc/local_storage" "$C/JetBrains/IdeaIC2026.1/LocalHistory/changes.storageData" "$C/ms-playwright/chromium-1/x.bin")
BEFORE=$(sums "${KEEP[@]}")
j() { jq -r --arg p "$1" "[.[]|select(.path==\$p)|$2][0]" "$OUT/$J.json"; }  # j PATH FIELD, in the list $J
size() { local b; b=$(j "$1" .bytes); echo "$b bytes, wanted $2 to $3"; [ "$b" != null ] && [ "$b" -ge "$2" ] && [ "$b" -le "$3" ]; }

section "B1 the list, with Brave open"
open -g "$HOME/Applications/Brave Browser.app"; sleep 2; J=dry-brave
guard 300 "$P" --cleanup-dry-run > "$OUT/$J.json" 2>"$OUT/err.txt"; rowsof < "$OUT/$J.json" | grep -E "Caches|Logs/Probe" | cut -c1-230
try "the list while Brave is open"; had "Brave runs" pgrep -f "Brave Browser.app"; did "the list is there" eq "$(j "$C/ProbeLinks" .chosen)" true
saw "Brave's cache waits" has "$(j "$C/BraveSoftware" '"\(.chosen) \(.locked)"')" 'false Skipped while Brave Browser is open'
for f in pypoetry/virtualenvs org.R-project.R deno JetBrains ms-playwright; do echo "    $f: $(jq -r --arg p "$C/$f" '.[]|select(.path|startswith($p) or (.=="'"$C/${f%%/*}"'"))|"\(.chosen) \(.path) \(.reason)"' "$OUT/$J.json" | head -3)"; done
starts() { jq -e --arg p "$1" '[.[]|select(.chosen)|.path as $q|select(($p|startswith($q+"/")) or $p==$q)]|length==0' "$OUT/$J.json"; }
for f in "$C/pypoetry/virtualenvs/my-project-py3.12" "$C/org.R-project.R/R/renv/cache" "$C/deno/location_data/abc" "$C/JetBrains/IdeaIC2026.1/LocalHistory/changes.storageData" "$C/ms-playwright/chromium-1"; do saw "not ticked: ${f#$C/}" starts "$f"; done
saw "a file that also lies in Documents is not counted" size "$C/ProbeHard" 900000 1100000
saw "two names of one file count once" size "$C/ProbeTwoNames" 9900000 10200000
pkill -f "Brave Browser.app"; sleep 2

section "B2 the cleanup"
start; cleaner; only; tap 'AXButton desc="Scan"' 1 1; waitfor 'AXButton desc="Review"' 300; tap 'AXButton desc="Review"' 1 1.5; shot clean-list
rm -rf "$C/ProbeSwap"; ln -s "$DOC/Precious" "$C/ProbeSwap"
ask "Move to Trash" clean; puppet scroll 960 480 -400; sleep 0.6; dump | python3 $ZD/ui.py sheet | tee -a "$OUT/clean-sheet.txt" | tail -12 | sed 's/^/    | /'; open -g "$HOME/Applications/Brave Browser.app"; open -g "$HOME/Applications/ProbeOpen.app"; sleep 2
python3 $ZD/trash.py before "$T/trash.json"
try "the cleanup"; had "the question" asks clean; had "Brave was opened after the scan" pgrep -f "Brave Browser.app"; had "its cache is in the question" grep -q BraveSoftware "$OUT/clean-sheet.txt"; had "what must stay is there" eq "$(echo "$BEFORE" | grep -c .)" ${#KEEP[@]}
go clean; for i in 1 2 3 4 5 6 7 8; do [ -n "$NOTE" ] && break; go clean-again; done
python3 $ZD/trash.py after "$T/trash.json" | tee "$OUT/trash.txt" | tail -40
did "a plain cache went" gone "$C/ProbeLinks/a.bin"; did "the log went" gone "$L/Logs/ProbeLog/p.log"
saw "everything that must stay is unchanged" intact "$BEFORE" "$(sums "${KEEP[@]}")"
saw "the part of the row that is not skipped went" gone "$C/ProbeSkip/other/o.bin"
saw "the locked file is there" is "$C/ProbeLocked/big.bin"
saw "the size Perch says is what is in the Trash" python3 $ZD/trash.py says "$NOTE" "$OUT/trash.txt"
saw "Perch names what stayed because its app is open" says 'items? (was|were) in use and stayed'
saw "Perch names what could not go" says 'could not be moved'
saw "Perch names what stayed for the skip list" says 'skip list'
try "a name with quotes and a line break"; had "the cleanup took place" gone "$C/ProbeLinks/a.bin"; saw "it went" gone "$C/a \"quote\" and
line/x.bin"
pkill -f "Brave Browser.app"; pkill -f ProbeOpen.app; quit; defaults delete $D cleanup.ignore
