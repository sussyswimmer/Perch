# Temporary: what the shortened notices look like, all by their width and some for real.
section "notices: the room each one needs"
see room "$Z/notices.txt" > "$OUT/room.txt"; grep -E "CUT|rows" "$OUT/room.txt"; sort -k2 -rn "$OUT/room.txt" | grep fits | head -8
judge "every notice with fixed words fits in the row" "$(within "$(grep -c "of 320" "$OUT/room.txt")" 90 200)" 1 "$(is "$(grep -c CUT "$OUT/room.txt")" 0)" "$(tail -1 "$OUT/room.txt")"
section "notices: for real"
defaults write $D launcher.enabled -bool true; defaults write $D launcher.guideShown -bool true; defaults write $D clips.enabled -bool true
start; closewin; osascript -e 'tell application "Finder"
activate
close every window
end tell'; sleep 0.5
# cmd NAME LAUNCHER-TEXT TITLE DETAIL
cmd() { T=$(now); go "$2" 0.1 && notice "$1" "$T" "$3" "$4" 6; sleep 2.6; }
cmd password "Generate Password" "Password copied" "It stays out of the clipboard history"
python3 -c 'print("one two three four\n"*250, end="")' > "$W/many.txt"; eye put "$W/many.txt"; cmd count "Count Copied Text" "1000 words" "4750 characters"
eye say "not base 64 at all !!"; cmd decode "Decode Base64 in Copied Text" "Nothing was decoded" "The copied text is not Base64 of text"
eye say "plain"; cmd lower "Make Copied Text Lowercase" "Nothing to change" "The copied text is like that already"
cmd reopen "Reopen Closed Finder Window" "No closed window to reopen" ""
cmd bluetooth "Toggle Bluetooth" "Bluetooth" ""
lclose; lopen; puppet type "timer 90.5m"; sleep 0.7; eye rows 2; T=$(now); puppet key return; notice timer "$T" "Timer started" "1 Hour 30 Minute 30 Second timer" 5; sleep 2
# text from the screen while the capture service goes away
R=$(pgrep -x replayd | head -1); echo "replayd ${R:-not there}"; [ -n "$R" ] && sudo kill -STOP "$R"; puppet key ctrl+opt+cmd+t; sleep 0.8; T=$(now); puppet drag 500 500 800 600 0.4; sleep 0.8; [ -n "$R" ] && sudo kill -9 "$R"; notice read-screen "$T" "Could not read the screen" "Check Screen Recording, reopen Perch" 12; sleep 3
section "notices: a disk image"
cp -R "$HOME/Applications/Tone.app" "$W/Little Studio.app"; hdiutil create -quiet -srcfolder "$W/Little Studio.app" -volname "Little Studio" "$HOME/Downloads/Little Studio.dmg"; ls -l "$HOME/Downloads" | tail -2
x=$(puppet ax | grep "AXMenuBarItem" | grep -v "\[0,1080" | tail -1 | sed -E 's/.*\[([0-9-]+),.*/\1/'); puppet click $((x + 12)) 14; sleep 1.2; puppet clickon Tools --role AXButton --exact | tail -1 | cut -c1-80; sleep 0.8; puppet clickon "Disk Images" | tail -1 | cut -c1-80; sleep 1; shot disk-images; T=$(now); puppet axpress "Install Little Studio.dmg" | tail -1 | cut -c1-100; notice install "$T" "Installed" "The image went to the Trash" 20; shot disk-image-after; puppet key esc; ls /Applications | grep -i "little\|tone"
section "notices: the files of the dock and the panel cannot be opened"
quit; ls -l "$SUP"/layout.json "$SUP"/notch.json; chmod 000 "$SUP/layout.json" "$SUP/notch.json"; chmod 555 "$SUP"; T=$(now); start; notice blocked-1 "$T" "is not saved" "Perch cannot open or move" 12; T=$(calc "$(now)+1"); sleep 4; notice blocked-2 "$T" "is not saved" "Perch cannot open or move" 12; since 0 | grep "is not saved" | cut -c1-170 | tail -4; shot blocked
quit; chmod 755 "$SUP"; chmod 644 "$SUP/layout.json" "$SUP/notch.json"
