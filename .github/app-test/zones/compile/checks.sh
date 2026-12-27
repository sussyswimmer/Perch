section "warnings"; sort -u app/warnings.txt | head -60
section "the checks Perch carries"
guard 200 "$P" --calc-check --all > "$OUT/calc-check.txt" 2>&1; echo "exit $?"; tail -4 "$OUT/calc-check.txt"; grep -E "FAIL|wrong" "$OUT/calc-check.txt" | head -20
guard 60 "$P" --layout-check > "$OUT/layout-check.txt" 2>&1; echo "exit $?"; grep -c PASS "$OUT/layout-check.txt"; grep FAIL "$OUT/layout-check.txt"
mkdir -p "$OUT/film"; guard 120 "$P" --icon-film-check "$OUT/film" > "$OUT/film-check.txt" 2>&1; echo "exit $?"; grep -c PASS "$OUT/film-check.txt"; grep FAIL "$OUT/film-check.txt"
guard 60 "$P" --dictation-keys-check > "$OUT/dictation-keys.txt" 2>&1; echo "exit $?"; tail -3 "$OUT/dictation-keys.txt"
guard 60 "$P" --daylight-check > "$OUT/daylight.txt" 2>&1; echo "exit $?"; grep -E "FAIL" "$OUT/daylight.txt"
