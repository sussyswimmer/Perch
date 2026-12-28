# What the real Dock shows for Calendar, at 64 and at 256 points, before Perch runs. The Dock is put back afterwards.
I="$OUT/icons"; mkdir -p "$I"
real() { # real NAME SIDE : a square of the display around Calendar in the Dock
  local p x y; p=$(AXAPP=Dock puppet center Calendar --exact 2>/dev/null | head -1); [ -n "$p" ] || { echo "no Calendar in the Dock"; return; }
  x=${p% *}; y=${p#* }; guard 12 screencapture -x -R$((x-$2/2)),$((y-$2/2)),$2,$2 "$I/dock-$1.png"; echo "the real Dock, $1 points, Calendar at $p"; }
section "the real Dock"
defaults export com.apple.dock "$I/before.plist"
for k in "autohide -bool false" "persistent-apps -array" "persistent-others -array" "show-recents -bool false" "magnification -bool false" "tilesize -int 64"; do defaults write com.apple.dock $k; done
for n in Notes Calendar Clock; do defaults write com.apple.dock persistent-apps -array-add "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>/System/Applications/$n.app</string><key>_CFURLStringType</key><integer>0</integer></dict></dict></dict>"; done
killall Dock; sleep 5; puppet move 300 300; sleep 0.3; real 64 76
defaults write com.apple.dock tilesize -int 256; killall Dock; sleep 4; puppet move 300 300; sleep 0.3; real 256 300
defaults delete com.apple.dock; defaults import com.apple.dock "$I/before.plist"; rm -f "$I/before.plist"; killall Dock; sleep 3
