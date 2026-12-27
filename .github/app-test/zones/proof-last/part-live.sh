# Temporary: the live choice after the capture service stood still, seen as soon as the service answers again.
section "area picture: the live choice"
SH="$HOME/shots"; mkdir -p "$SH"; quit; defaults write $D shots.enabled -bool true; defaults write $D shots.folder "$SH"; defaults write $D shots.freeze -bool true
defaults write $D shots.keys -data "$(data '{"combos":{"full":{"code":20,"mods":6400},"area":{"code":21,"mods":6400},"picker":{"code":23,"mods":6400}},"cleared":[]}')"
start; closewin; R=$(pgrep -x replayd | head -1); [ -n "$R" ] || { guard 8 screencapture -x "$W/x.png"; R=$(pgrep -x replayd | head -1); }; sudo kill -STOP "$R"; sleep 0.3; ST=$(ps -o stat= -p "$R" | cut -c1)
T=$(now); puppet key ctrl+opt+cmd+4; A=""; B=""; for i in $(seq 1 34); do L=$(puppet windows Perch | grep "layer 999" | grep -oE '#[0-9]+' | head -1); NW=$(now); [ -z "$A" ] && [ -n "$L" ] && { A=$L; TA=$NW; }; [ -n "$A" ] && [ -n "$L" ] && [ "$L" != "$A" ] && { B=$L; TB=$NW; break; }; sleep 0.05; done
sudo kill -CONT "$R"; sleep 1; shot live-choice; WORDS=$(hand read "$(ls -t "$OUT"/*live-choice.png | head -1)" 2>/dev/null | cut -c1-400); GAVE=$(calc "${TB:-0}-${TA:-0}")
judge "after two seconds the live screen can be drawn on, and says so" "$(is "$ST" T)" "$([ -n "$A" ] && echo 1 || echo 0)" "$(both "$([ -n "$B" ] && echo 1 || echo 0)" "$(within "$GAVE" 1.7 2.8)" "$(has "$(letters "$WORDS")" dragtocapture)")" "cover $A, then $B after $GAVE s; macOS reads: $WORDS"
puppet key esc; sleep 0.5; echo "  covers after Esc: $(puppet windows Perch | grep -c "layer 999")"; quit; defaults write $D shots.enabled -bool false; start; closewin
