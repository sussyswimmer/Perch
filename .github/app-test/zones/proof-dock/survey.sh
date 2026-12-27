# What Calendar's icon is made of, and what the real Dock shows. Temporary.
CAL=/System/Applications/Calendar.app; I="$OUT/icons"; mkdir -p "$I"
real() { # real NAME: a picture of the first two icons of the Dock
  local f="$I/dock-$1.png" p; p=$(AXAPP=Dock puppet center Calendar --exact 2>/dev/null | head -1); [ -n "$p" ] && AT="$p"
  set -- $AT; [ $# = 2 ] || { echo "no place for Calendar in the Dock"; return; }
  guard 12 screencapture -x -R$(($1-175)),$(($2-165)),700,330 "$f"; echo "Dock, $(basename "$f"), Calendar at $AT"; }
dockset() { killall Dock 2>/dev/null; sleep "${1:-4}"; puppet move 300 300; sleep 0.3; }
section "what Calendar carries"
ls -la "$CAL/Contents" "$CAL/Contents/Resources" | grep -v lproj | cut -c1-110 | head -60
find "$CAL/Contents" \( -name '*.icns' -o -name '*.car' -o -iname '*dock*' -o -name '*.icon' \) | head -30
n=0; find "$CAL/Contents" -name '*.icns' | while read -r f; do n=$((n+1)); iconlook icns "$f" "$I/icns-$n-$(basename "$f" .icns).png"; done
find "$CAL/Contents" -name '*.car' | while read -r f; do echo "== $f"; assetutil -I "$f" 2>/dev/null > "$I/car.json"; python3 - "$I/car.json" <<'PY'
import json,sys
for r in json.load(open(sys.argv[1])):
    print("  ", {k: v for k, v in r.items() if k in ("Name", "RenditionName", "AssetType", "PixelWidth", "PixelHeight", "Scale", "Appearance")}) if any(w in json.dumps(r).lower() for w in ("icon", "empty", "appicon", "calendar", "dock", "date")) else None
PY
  python3 -c 'import json,sys;print("\n".join(sorted({r.get("Name","") for r in json.load(open(sys.argv[1]))})))' "$I/car.json" | grep -iE 'icon|empty|^app|calendar|dock|date' | head -25 | while read -r n; do iconlook res "$(dirname "$(dirname "$(dirname "$f")")")" "$n" "$I/car-$(basename "$(dirname "$(dirname "$(dirname "$f")")")" | tr . -)-$(echo "$n" | tr '/ ' '__').png"; done; done; rm -f "$I/car.json"
P2=$(find "$CAL/Contents" -name '*.docktileplugin' | head -1); [ -n "$P2" ] && { ls -laR "$P2" | grep -v lproj | head -40; for b in "$P2"/Contents/MacOS/*; do strings -a "$b" | grep -iE 'font|icon|empty|MMM|EEE|ccc|LLL|image|color|weight|day|month|dark|light|tint' | sort -u | head -90; done; cp "$P2/Contents/Info.plist" "$I/plugin.plist"; }
section "what macOS hands out"
for n in Calendar Clock; do iconlook reps "/System/Applications/$n.app"; iconlook ws "/System/Applications/$n.app" "$I/ws-$n.png" 1024; done
defaults read -g | grep -iE 'icon|AppleInterface' ; sw_vers -productVersion
w=0; [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] && w=1
iconlook ours $CAL "$I/ours-today.png" "$(date +%F)" en_US $w; iconlook ours $CAL "$I/ours-0101.png" 2027-01-01 en_US $w; iconlook ours $CAL "$I/ours-1120-fr.png" 2027-11-20 fr_FR $w
for v in "semibold light" "bold regular" "heavy thin" "medium light"; do WEIGHTS="$v" iconvar ours $CAL "$I/var-$(echo $v | tr " " -).png" "$(date +%F)" en_US $w; done
section "the real Dock"
defaults export com.apple.dock "$I/before.plist"
defaults write com.apple.dock autohide -bool false; defaults write com.apple.dock autohide-delay -float 0; defaults write com.apple.dock persistent-apps -array; defaults write com.apple.dock persistent-others -array; defaults write com.apple.dock show-recents -bool false
for n in Calendar Clock Notes; do defaults write com.apple.dock persistent-apps -array-add "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>/System/Applications/$n.app</string><key>_CFURLStringType</key><integer>0</integer></dict></dict></dict>"; done
defaults write com.apple.dock tilesize -int 256; defaults write com.apple.dock largesize -int 512; defaults write com.apple.dock magnification -bool false
AT=""; dockset 5; real today; pgrep -lf -i 'dock' | head -5
defaults write com.apple.dock magnification -bool true; dockset 4; set -- $AT; puppet move $1 $(($2-10)); sleep 1.5; guard 12 screencapture -x "$I/magnified.png"; puppet move 300 300; defaults write com.apple.dock magnification -bool false; dockset
T0=$(date +%s); M0=$(python3 -c 'import time;print(int(time.monotonic()))')
clockback() { local m; m=$(python3 -c 'import time;print(int(time.monotonic()))'); sudo date "$(date -r $((T0+m-M0)) +%m%d%H%M%Y.%S)" >/dev/null; date; }
sudo date 010110302027 >/dev/null; date; dockset; real jan-1; clockback
LG=$(defaults read -g AppleLanguages 2>/dev/null); echo "languages: $LG"; defaults write -g AppleLanguages '("fr-FR","en-US")'; dockset; real french; if [ -n "$LG" ]; then defaults write -g AppleLanguages "$LG"; else defaults delete -g AppleLanguages; fi
defaults write -g AppleInterfaceStyle Dark; dockset; real dark-mode; iconlook ws $CAL "$I/ws-dark-mode.png" 512; defaults delete -g AppleInterfaceStyle
if [ $w = 1 ]; then
  for th in RegularDark ClearLight ClearDark TintedLight TintedDark; do
    defaults write -g AppleIconAppearanceTheme "$th"; killall iconservicesagent 2>/dev/null; dockset; real "$th"; iconlook ws $CAL "$I/ws-$th.png" 512; iconlook ours $CAL "$I/ours-$th.png" "$(date +%F)" en_US 1
  done
  defaults delete -g AppleIconAppearanceTheme; killall iconservicesagent 2>/dev/null
fi
defaults delete com.apple.dock; defaults import com.apple.dock "$I/before.plist"; rm -f "$I/before.plist"; dockset
