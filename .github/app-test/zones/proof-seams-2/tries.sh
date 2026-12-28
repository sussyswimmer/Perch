# over_ WHAT NAME ROUND : Finder in front, that thing of Perch open over it, Escape twice
over_() { local a b; folder; try "$2, Escape twice ($3)"; had "Finder is in front" eq "$(front)" Finder; had "it shows Tulips" eq "$(finds)" Tulips; show_ $1; had "$2 is open" open_ $1; had "Finder is still in front" eq "$(front)" Finder; who_ "with it open"; [ $3 = 1 ] && shot "$1"
  puppet key esc; sleep 1.2; a="$(is_ $1) $(finds)"; echo "    after one Escape: $a"; [ $3 = 1 ] && shot "$1-esc"; did "Escape could be judged" has "$a" "^(open|gone) (Tulips|Beds|Garden)$"; saw "it is gone" has "$a" "^gone"; saw "the folder stayed" has "$a" "Tulips$"
  puppet key esc; sleep 1.2; b="$(is_ $1) $(finds)"; echo "    after the second: $b"; saw "Finder goes up a folder" eq "$b" "gone Beds"; away_ $1; rest; }
section "Escape goes up a folder"; with finder.escUp
folder; try "Escape alone"; had "Finder is in front" eq "$(front)" Finder; had "it shows Tulips" eq "$(finds)" Tulips; who_ "Finder alone"; puppet key esc; sleep 1; saw "it goes up a folder" eq "$(finds)" Beds
for r in 1 2; do over_ area "the choice of an area" $r; over_ text "the box for text" $r; over_ small "the small window of a tile" $r; over_ folder "an open folder of the dock" $r; over_ panel "the notch panel" $r; done
# all three on top of each other
folder; try "an area over the notch panel, Escape three times"; show_ panel; had "the panel is open" open_ panel; puppet key ctrl+opt+cmd+4; sleep 1.4; had "the choice is on the screen" open_ area; had "the panel is still open" open_ panel; had "Finder is in front" eq "$(front)" Finder; had "it shows Tulips" eq "$(finds)" Tulips; shot area-panel
S=""; for i in 1 2 3; do puppet key esc; sleep 1.2; S="$S$(is_ area) $(is_ panel) $(finds); "; done; echo "    after each: $S"; did "it could be judged" has "$S" "(Tulips|Beds|Garden); $"; saw "first the choice, then the panel, then the folder" eq "$S" "gone open Tulips; gone gone Tulips; gone gone Beds; "; away_ area; away_ panel; rest

section "Q in the switcher"; with finder.quitCloses finder.pasteAsFile
folder; try "Command and Q alone"; had "Finder is in front" eq "$(front)" Finder; had "it has a window" eq "$(count)" 1; puppet key cmd+q; sleep 2; saw "its windows are closed" eq "$(count)" 0
for r in 1 2; do wina; osascript -e 'tell application "WinA" to activate' >/dev/null 2>&1; sleep 0.6; folder; try "Command-Tab and Q over Finder ($r)"; had "Finder is in front" eq "$(front)" Finder; had "it has a window" eq "$(count)" 1; had "WinA runs" runs WinA
  OUT="$OUT" hand cmdtab tab sleep:0.5 cards shot:switch-$r key:12 sleep:1.2 shot:switch-$r-q esc > "$W/tab.txt"; sleep 1; sed 's/^/    /' "$W/tab.txt" | head -14; echo "    now WinA $(runs WinA && echo runs || echo has quit), Finder has $(count) windows"
  did "WinA was marked" has "$(cat "$W/tab.txt")" "MARKED WinA"; saw "WinA has quit" not runs WinA; saw "Finder keeps its window" eq "$(count)" 1; done
aside() { mkdir -p "$W/aside"; mv "$FOLD"/Pasted* "$W/aside/" 2>/dev/null; }
pasted() { ls "$FOLD" | grep -c Pasted; }
printf 'three tulips' | pbcopy; folder; try "Command and V alone"; had "Finder is in front" eq "$(front)" Finder; had "no such file yet" eq "$(pasted)" 0; puppet key cmd+v; sleep 2; saw "the text is a file" eq "$(pasted)" 1; aside
wina; osascript -e 'tell application "WinA" to activate' >/dev/null 2>&1; sleep 0.6; folder; printf 'three tulips' | pbcopy; try "Command-Tab and V over Finder"; had "Finder is in front" eq "$(front)" Finder; had "no such file yet" eq "$(pasted)" 0
OUT="$OUT" hand cmdtab tab sleep:0.5 cards key:9 sleep:0.6 shot:switch-v cards esc > "$W/tab.txt"; sleep 1.5; sed 's/^/    /' "$W/tab.txt" | head -14; did "the switcher was open" has "$(cat "$W/tab.txt")" "MARKED"; saw "no file was made" eq "$(pasted)" 0; aside

section "the launcher over Finder"; with finder.returnOpens finder.deleteTrash finder.escUp
note_() { [ -f "$FOLD/note.txt" ]; }
fresh() { note_ || echo tulip > "$FOLD/note.txt"; }
folder; choose "$FOLD"; choose "$FOLD/note.txt"; try "Return in the launcher"; pkill -x Calculator; pkill -x TextEdit; sleep 0.5; had "Finder is in front" eq "$(front)" Finder; had "the file is selected" eq "$(chosen)" note.txt; show_ launcher; had "the launcher is open" open_ launcher; who_ "with it open"; puppet type calculator; sleep 0.8; had "the word is in it" eq "$(eye field)" calculator; shot launcher
puppet key return; upto 8 runs Calculator; echo "    front $(front), launcher $(is_ launcher)"; saw "Calculator opens" runs Calculator; saw "the file is not opened" not runs TextEdit; pkill -x Calculator; sleep 0.8
fresh; folder; choose "$FOLD/note.txt"; try "Delete in the launcher"; had "Finder is in front" eq "$(front)" Finder; had "the file is selected" eq "$(chosen)" note.txt; show_ launcher; had "the launcher is open" open_ launcher; puppet type tulips; sleep 0.6; had "the word is in it" eq "$(eye field)" tulips
puppet key delete; sleep 0.9; saw "one letter went" eq "$(eye field)" tulip; saw "the file is still there" note_; for i in 1 2; do open_ launcher || break; puppet key esc; sleep 0.8; done; saw "Escape put the launcher away" eq "$(is_ launcher)" gone; saw "the folder stayed" eq "$(finds)" Tulips
pkill -x TextEdit; fresh; folder; choose "$FOLD/note.txt"; try "Return alone"; had "Finder is in front" eq "$(front)" Finder; had "the file is selected" eq "$(chosen)" note.txt; had "TextEdit does not run" not runs TextEdit; puppet key return; upto 8 runs TextEdit; saw "the file is opened" runs TextEdit; pkill -x TextEdit; sleep 1
fresh; folder; choose "$FOLD/note.txt"; try "Delete alone"; had "Finder is in front" eq "$(front)" Finder; had "the file is selected" eq "$(chosen)" note.txt; had "the file is there" note_; puppet key delete; sleep 2; saw "the file is in the Trash" not note_
folder; closed; only
