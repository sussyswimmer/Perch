# Notes: letters typed very fast are all kept, and the last ones are there after Perch quits a moment later.
NO="$SUP/notes.json"
val() { puppet value Note --role AXTextArea 2>/dev/null; }
full() { python3 -c 'import json,sys;print("\n".join(n["text"] for n in json.load(open(sys.argv[1]))))' "$NO" 2>/dev/null; }
line() { full | grep -qxF "$1"; }
opened() { local i; for i in 1 2 3 4 5; do val >/dev/null && return 0; sleep 0.4; done; return 1; }
fresh() { quit || force; start; closewin; go "Floating Notes" 1 && opened; }
section "notes: fast typing"
quit || force; mkdir -p "$SUP"; [ -f "$NO" ] && cp "$NO" "$W/notes-before.json"; echo '[]' > "$NO"; start; closewin; go "Floating Notes" 1; opened && R=1 || R=0
seen=0; good=0; empty=0; TM=""
for i in 1 2 3 4 5 6 7 8 9 10; do
  t="round $i the quick brown fox jumps over END$i"; puppet key cmd+n; sleep 0.35; [ -z "$(val)" ] && empty=$((empty+1)); puppet type "$t"; t1=$(now); w="$(val)"
  case "$w" in "round $i"*) seen=$((seen+1)) ;; esac
  upto 3 line "$t"; TM="$TM $(calc "$(now)-$t1")"; line "$t" && [ "$w" = "$t" ] && good=$((good+1)) || echo "  $i: the window has '$w', the file '$(full | grep "round $i " | head -1)'"
done
shot notes; judge "ten notes typed fast, each whole in its window and on the disk" "$(both $R "$(is $empty 10)")" "$(is $seen 10)" "$(is $good 10)" "$good of 10 whole; seconds until each was on the disk:$TM"
puppet key cmd+z; sleep 0.5; A="$(val)"; sleep 1; F="$(full | head -1)"; judge "what is taken back with Command Z is taken back on the disk too" "$(is $good 10)" "$(no "$(is "$A" "$w")")" "$(is "$F" "$A")" "window '$A', disk '$F'"
puppet key cmd+shift+z; sleep 1.5; B="$(val)"; F="$(full | head -1)"; judge "and what is brought back again" "$(no "$(is "$A" "$w")")" "$(is "$B" "$w")" "$(is "$F" "$B")" "window '$B', disk '$F'"
section "notes: quit right after typing"
for i in 1 2 3; do
  room 40 "the last letters, time $i" || break
  t="last words of quit $i LASTWORDS"; fresh && R=1 || R=0; puppet key cmd+n; sleep 0.4; [ -z "$(val)" ] || R=0; puppet type "$t"; sleep 0.12; w="$(val)"; quit && Q=1 || Q=0
  judge "the last letters are there after a quit, time $i" $R "$(both $Q "$(some "$w")")" "$(yes_ line "$t")" "the window had '$w', the disk has '$(full | grep "quit $i" | head -1)'"
done
start; closewin; go "Floating Notes" 1; opened && R=1 || R=0; w="$(val)"; judge "after Perch is opened again the note shows them" "$(both $R "$(yes_ line "$t")")" "$(some "$w")" "$(is "$w" "$t")" "the window has '$w'"; go "Floating Notes" 0.5
