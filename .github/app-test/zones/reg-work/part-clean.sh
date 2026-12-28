# The cleaner on made-up rubbish, beside files that must stay. Two apps are opened while the question stands.
# The other folders do not begin with the name of those apps: Perch leaves a folder alone that begins with the name of an open app or its maker.
source "$Z/remove.sh"; DOC="$HOME/Documents"
section "cleaner: things to clean, and things to keep"
closewin; quit || force
put "$DOC/Precious/thesis.txt" "a thesis"; blob "$DOC/Precious/photo.bin" 2000000; put "$DOC/Precious2/letter.txt" "a letter"
blob "$C/QuinceLinks/a.bin" 3000000; ln -s "$DOC/Precious2" "$C/QuinceLinks/link"
blob "$C/QuinceSkip/keep/k.bin" 3000000; blob "$C/QuinceSkip/other/o.bin" 3000000; defaults write $D cleanup.ignore -string "~/Library/Caches/QuinceSkip/keep"
blob "$DOC/hard.bin" 30000000; mkdir -p "$C/QuinceHard"; ln "$DOC/hard.bin" "$C/QuinceHard/h.bin"; blob "$C/QuinceHard/own.bin" 1000000
blob "$C/QuinceLocked/big.bin" 40000000; blob "$C/QuinceLocked/small.bin" 2000000; chflags uchg "$C/QuinceLocked/big.bin"
blob "$C/a \"quote\" and
line/x.bin" 3000000
put "$C/pypoetry/virtualenvs/my-project-py3.12/bin/python"; blob "$C/pypoetry/virtualenvs/my-project-py3.12/lib/site.bin" 4000000
blob "$C/JetBrains/IdeaIC2026.1/LocalHistory/changes.storageData" 1000000; blob "$L/Logs/QuinceLog/p.log" 3000000
mkapp "$HOME/Applications/ProbeOpen.app" com.probe.open; mkapp "$HOME/Applications/ProbeBehind.app" com.probe.behind 1.0 "<key>LSUIElement</key><true/>"; mkapp "$HOME/Applications/ProbeShut.app" com.probe.shut
for n in open behind shut; do blob "$C/com.probe.$n/c.bin" 5000000; done
KEEP=("$DOC/Precious/thesis.txt" "$DOC/Precious/photo.bin" "$DOC/Precious2/letter.txt" "$DOC/hard.bin" "$C/QuinceSkip/keep/k.bin" "$C/com.probe.open/c.bin" "$C/com.probe.behind/c.bin" "$C/pypoetry/virtualenvs/my-project-py3.12/bin/python" "$C/JetBrains/IdeaIC2026.1/LocalHistory/changes.storageData")
BEFORE=$(sums "${KEEP[@]}"); sheet() { grep -qF "$1" "$OUT/clean-sheet.txt"; }
section "cleaner: the cleanup"
start; cleaner; only; tap 'AXButton desc="Scan"' 1 1; waitfor 'AXButton desc="Review"' 150; tap 'AXButton desc="Review"' 1 1.5; shot clean-list
ask "Move to Trash" clean; puppet scroll 960 480 -400; sleep 0.6; dump | python3 $ZD/ui.py sheet >> "$OUT/clean-sheet.txt"; python3 $ZD/trash.py before "$T/trash.json"
try "the cleanup"; had "the question" asks clean; had "what must stay is there" eq "$(echo "$BEFORE" | grep -c .)" ${#KEEP[@]}
for n in com.probe.open com.probe.behind com.probe.shut QuinceLinks QuinceHard QuinceSkip QuinceLocked QuinceLog; do had "$n is in the question" sheet "$n"; done
saw "the Python environments of a project are not in it" not sheet pypoetry; saw "nor what an editor keeps of a project" not sheet JetBrains; saw "nothing of Documents is in it" not sheet "~/Documents"
had "none of the apps runs" not pgrep -f 'Probe(Open|Behind|Shut).app/'; opened "$HOME/Applications/ProbeOpen.app"; opened "$HOME/Applications/ProbeBehind.app"; had "one with a window runs" runs "$HOME/Applications/ProbeOpen.app"; had "one without a window runs" runs "$HOME/Applications/ProbeBehind.app"
go clean; for i in 1 2 3 4 5; do [ -n "$NOTE" ] && break; sleep 2; page; NOTE=$(python3 $ZD/ui.py note "$SAID" < "$T/page.txt"); done; echo "    says: $NOTE"
python3 $ZD/trash.py after "$T/trash.json" > "$OUT/trash.txt"; tail -3 "$OUT/trash.txt"
did "a plain cache went" gone "$C/QuinceLinks/a.bin"; did "the cache of the closed app went" gone "$C/com.probe.shut/c.bin"; did "the log went" gone "$L/Logs/QuinceLog/p.log"
saw "everything that must stay is unchanged" intact "$BEFORE" "$(sums "${KEEP[@]}")"
saw "the part of a folder that is not on the skip list went" gone "$C/QuinceSkip/other/o.bin"; saw "the locked file is there" is "$C/QuinceLocked/big.bin"; saw "a name with quotes and a line break went" gone "$C/a \"quote\" and
line/x.bin"
saw "the size Perch says is what is in the Trash" python3 $ZD/trash.py says "$NOTE" "$OUT/trash.txt"
saw "Perch says that two stayed because their apps are open" says '2 items were in use and stayed'; saw "it names what stayed for the skip list" says 'skip list'; saw "it names what could not go" says '1 item could not be moved'
kill_ ProbeOpen.app; kill_ ProbeBehind.app; quit || force; defaults delete $D cleanup.ignore 2>/dev/null; chflags nouchg "$C/QuinceLocked/big.bin"; rm -rf "$HOME/Applications"/Probe*.app "$C/QuinceLocked"; counts
