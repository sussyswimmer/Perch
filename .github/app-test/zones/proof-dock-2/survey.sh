# What Calendar's icon is made of, and what the real Dock shows. Temporary.
CAL=/System/Applications/Calendar.app; I="$OUT/icons"; mkdir -p "$I"
real() { # real NAME: a picture of the first two icons of the Dock
  local f="$I/dock-$1.png" p; p=$(AXAPP=Dock puppet center Calendar --exact 2>/dev/null | head -1); [ -n "$p" ] && AT="$p"
  set -- $AT; [ $# = 2 ] || { echo "no place for Calendar in the Dock"; return; }
  guard 12 screencapture -x -R$(($1-175)),$(($2-165)),700,330 "$f"; echo "Dock, $(basename "$f"), Calendar at $AT"; }
dockset() { killall Dock 2>/dev/null; sleep "${1:-4}"; puppet move 300 300; sleep 0.3; }
section "what macOS hands out"
for n in Calendar Clock; do iconlook reps "/System/Applications/$n.app"; iconlook ws "/System/Applications/$n.app" "$I/ws-$n.png" 1024; done
defaults read -g | grep -iE 'icon|AppleInterface' ; sw_vers -productVersion
w=0; [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] && w=1
iconlook ours $CAL "$I/ours-today.png" "$(date +%F)" en_US $w; iconlook ours $CAL "$I/ours-0101.png" 2027-01-01 en_US $w; iconlook ours $CAL "$I/ours-1120-fr.png" 2027-11-20 fr_FR $w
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
LO=$(defaults read -g AppleLocale 2>/dev/null); echo "locale: $LO"
country() { # country NAME LANGUAGE LOCALE: what the real Dock shows and what Perch draws, with the language and the region of the Mac set so
  defaults write -g AppleLanguages "(\"$2\",\"en-US\")"; defaults write -g AppleLocale "$3"; dockset; echo "-- $1: $2 $3"; real "in-$1"; iconlook today $CAL "$I/ours-in-$1.png" $w; }
country persian fa-IR fa_IR; country persian-gregorian fa-IR fa_IR@calendar=gregorian; country arabic ar-SA ar_SA; country arabic-egypt ar-EG ar_EG; country hebrew en-US en_US@calendar=hebrew; country japanese ja-JP ja_JP; country german de-DE de_DE
if [ -n "$LG" ]; then defaults write -g AppleLanguages "$LG"; else defaults delete -g AppleLanguages; fi
if [ -n "$LO" ]; then defaults write -g AppleLocale "$LO"; else defaults delete -g AppleLocale; fi
defaults write -g AppleInterfaceStyle Dark; dockset; real dark-mode; iconlook ws $CAL "$I/ws-dark-mode.png" 512; defaults delete -g AppleInterfaceStyle
if [ $w = 1 ]; then
  for th in RegularDark ClearLight ClearDark TintedLight TintedDark; do
    defaults write -g AppleIconAppearanceTheme "$th"; killall iconservicesagent 2>/dev/null; dockset; real "$th"; iconlook ws $CAL "$I/ws-$th.png" 512; iconlook ours $CAL "$I/ours-$th.png" "$(date +%F)" en_US 1
  done
  defaults delete -g AppleIconAppearanceTheme; killall iconservicesagent 2>/dev/null
fi
defaults delete com.apple.dock; defaults import com.apple.dock "$I/before.plist"; rm -f "$I/before.plist"; dockset
