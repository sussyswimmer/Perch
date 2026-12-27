# Temporary: the shortened notices that were not seen yet.
section "notices: the ones that are left"
defaults write $D launcher.enabled -bool true; defaults write $D launcher.guideShown -bool true; start; closewin; osascript -e 'tell application "Finder"
activate
close every window
end tell'; sleep 2.5
for i in 1 2 3 4 5 6 7 8; do T=$(now); go "Reopen Closed Finder Window" 0.1; waitev "$T" 2 "notch .*No closed window" && break; done; notice reopen "$T" "No closed window to reopen" "" 1; sleep 2
[ -d "$HOME/Applications/Tone.app" ] && { cp -R "$HOME/Applications/Tone.app" "$W/Little Studio.app"; hdiutil create -quiet -srcfolder "$W/Little Studio.app" -volname "Little Studio" "$HOME/Downloads/Little Studio.dmg"; }; ls "$HOME/Downloads" | tail -2; sleep 6
x=$(puppet ax | grep "AXMenuBarItem" | grep -v "\[0,1080" | tail -1 | sed -E 's/.*\[([0-9-]+),.*/\1/'); puppet click $((x + 12)) 14; sleep 1.2; puppet clickon Tools --role AXButton --exact | tail -1 | cut -c1-80; sleep 0.8; puppet axpress "Disk Images" | tail -1 | cut -c1-80; sleep 1.2; shot disk-images; T=$(now); puppet axpress "Install Little Studio.dmg" | tail -1 | cut -c1-100
notice install "$T" "Installed" "The image went to the Trash" 20; ls /Applications | grep -i little; puppet key esc
quit; [ -f "$SUP/notch.json" ] || echo '{}' > "$SUP/notch.json"; chmod 000 "$SUP/notch.json"; chmod 555 "$SUP"; T=$(now); start; notice blocked "$T" "is not saved" "Perch cannot open or move" 14; since "$T" | grep notch | cut -c1-160 | head -5; quit; chmod 755 "$SUP"; chmod 644 "$SUP/notch.json"
