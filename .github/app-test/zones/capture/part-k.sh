# Temporary: typing in a field of Perch for comparison, pasting after a grab, and the phone page in Safari.
section "typing in the search of the settings, for comparison"
start; sleep 1; puppet ax | grep -i "AXTextField" | head -3; X=$(puppet ax | grep "AXTextField" | head -1 | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\].*/\1 \2/'); echo "field at ${X:-nowhere}"; if [ -n "$X" ]; then read -r a b <<< "$X"; puppet click $((a + 40)) $((b + 8)); sleep 0.6; bin/words focus; puppet type "dictation"; sleep 0.6; bin/words focus; shot typed-in-search; fi; closewin
section "paste after a grab"
defaults write $D clips.grabKey -bool true; quit; start; closewin; sleep 1; closewin; card
kit text "Invoice 4711" 60 700 160 "$HOME/words.png"; qlmanage -p "$HOME/words.png" >/dev/null 2>&1 & sleep 3; Q=$(puppet windows | grep "^qlmanage" | head -1); read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; echo "$Q"
if [ -n "$fh" ]; then
  puppet drag $((fx + fw / 2)) $((fy + 12)) $((fx + fw / 2 + 450)) $((fy + 212)) 0.5; sleep 0.6; Q=$(puppet windows | grep "^qlmanage" | head -1); echo "$Q"; read -r fx fy fw fh <<< "$(echo "$Q" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"
  open -a TextEdit; sleep 2.5; puppet key cmd+n; sleep 1; T=$(puppet windows TextEdit | grep "layer 0" | head -1); read -r tx ty tw th <<< "$(echo "$T" | sed -E 's/.*\[([0-9-]+),([0-9-]+) ([0-9]+)x([0-9]+)\]/\1 \2 \3 \4/')"; echo "$T"
  [ -n "$th" ] && { puppet click $((tx + 60)) $((ty + 140)); puppet type "Before "; sleep 0.4; echo "document: \"$(bin/words com.apple.TextEdit)\", front $(puppet front)"
  puppet key ctrl+opt+cmd+t; sleep 1; puppet drag $((fx + 6)) $((fy + 34)) $((fx + fw - 40)) $((fy + fh - 6)) 0.5; sleep 2.5; kit pb; puppet key cmd+v; sleep 0.8; echo "Command-V: \"$(bin/words com.apple.TextEdit)\", front $(puppet front)"; shot paste-after-grab
  puppet click $((tx + 60)) $((ty + 140)); sleep 0.5; puppet key cmd+v; sleep 0.8; echo "after a click in the document, Command-V: \"$(bin/words com.apple.TextEdit)\""; }
fi
pkill -x TextEdit; pkill -x qlmanage; sleep 1; defaults write $D clips.grabKey -bool false; quit
section "the phone page in Safari, written down"
sudo safaridriver --enable 2>&1 | head -3; mkdir -p "$HOME/safari-three" "$HOME/send"
kit tall 1200 900 "$HOME/send/Pic_1.png"; echo "this is not a picture" > "$HOME/send/Pic_2.png"; kit tall 800 900 "$HOME/send/Pic_3.png"; kit tall 2400 1800 "$HOME/send/Pic_4.png"; ls -l "$HOME/send" | awk '{print $5, $9}'
guard 420 python3 -u "$Z/safari3.py" "$P" "$HOME/safari-three" "$HOME/send"; pkill -x safaridriver; pkill -x Safari; sleep 1
