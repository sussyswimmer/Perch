# ⇧⌘T in Finder brings back the window that was closed last
section "I a closed Finder window comes back with shift-command-T"
wquit WinA WinB WinC WinM
ONLY="${FINDER:-control|one of two|the red button, of|right after|three in a row|^tabs|Perch opens while|starts again}" BUDGET=$((1330 - $(spent))) python3 -u $Z/finder.py || FAILS=$((FAILS+1))
