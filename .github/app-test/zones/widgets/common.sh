Z=.github/app-test/zones/widgets
swiftc -O $Z/notif.swift -o /tmp/notif 2>&1 | grep error:
W=1920; H=1080; ICON=52
defaults write $D film.lookMigrated -bool true; defaults write $D soft.lookMigrated -bool true
# lay "kind:size,..." : Perch starts again with these tiles
lay() { quit || force; python3 $Z/tiles.py "$1" $W $H $ICON; start; sleep 2; }
# at KIND:S -> x y of that tile
pos() { grep "^$1 " /tmp/pos.txt | head -1 | cut -d' ' -f2,3; }
bar() { shot "$1" 0 $((H-90)) $W 90; }
texts() { puppet ax $D 14 2>/dev/null | grep -E 'AXStaticText|AXButton|AXImage|AXTextField|AXSlider|AXUnknown' | grep -v 'AXMenu\|Perch panel' | sed 's/^ *//' | cut -c1-170; }
away() { puppet move 960 500 4; sleep 0.8; }
# hover KIND:S NAME : rests on a tile and takes a picture of the lower half
hover() { away; puppet move $(pos "$1") 6; sleep 1.3; shot "$2" 0 $((H-460)) $W 460; puppet windows Perch | grep -v 'layer 27'; }
