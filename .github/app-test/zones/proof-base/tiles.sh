section "the green button"
defaults write $D windows.maximize -bool true; quit || force; start >/dev/null; closewin
green() { local z; z=$(hand button "$1" "$2" AXZoomButton); puppet click $z; sleep 1; puppet move 1500 900; }
back; do_ maximize; same "Maximize" "$AREA" "$(fr $T "$W")"; green $T "$W"; same "green after Maximize goes back" "$W0" "$(fr $T "$W")"
back; hand ring return; same "the ring's Maximize" "$AREA" "$(fr $T "$W")"; green $T "$W"; same "green after the ring goes back" "$W0" "$(fr $T "$W")"
back; green $T "$W"; same "green fills" "$AREA" "$(fr $T "$W")"; green $T "$W"; same "green again goes back" "$W0" "$(fr $T "$W")"; green $T "$W"; same "and fills again" "$AREA" "$(fr $T "$W")"; do_ restore; echo "size before, after green: $(fr $T "$W")"
back; do_ left; L=$(fr $T "$W"); green $T "$W"; same "green on a left half fills" "$AREA" "$(fr $T "$W")"; green $T "$W"; echo "green again after a half: $(fr $T "$W") (half was $L, own size $W0)"
wopen WinG "Golf:300,200,700,500"; hand set WinG Golf $AREA; sleep 0.3; echo "filled by hand: $(fr WinG Golf)"; green WinG Golf; sleep 1.5; echo "green on a window that fills the screen by itself: $(fr WinG Golf) full screen $(hand isset WinG Golf AXFullScreen)"; shot green-own; [ "$(fr WinG Golf)" != "$AREA" ] && pass "macOS gets the click" || fail "the click does nothing"
hand put WinG Golf AXFullScreen false >/dev/null; sleep 2; wquit WinG; defaults write $D windows.maximize -bool false
section "thirds meet"
meets() { local n="$1"; shift; python3 - "$n" "$@" <<'P'
import sys
n=sys.argv[1]; f=[tuple(map(float,a.split())) for a in sys.argv[2:]]; A,a,b,c,ab,bc,t,m,u=f; bad=[]
def eq(w,p,q):
    if p!=q: bad.append("%s: %g and %g"%(w,p,q))
eq("first starts",a[0],A[0]); eq("first|center",a[0]+a[2],b[0]); eq("center|last",b[0]+b[2],c[0]); eq("last ends",c[0]+c[2],A[0]+A[2]); eq("first two|last",ab[0]+ab[2],c[0]); eq("first|last two",a[0]+a[2],bc[0])
eq("top|middle",t[1]+t[3],m[1]); eq("middle|bottom",m[1]+m[3],u[1]); eq("bottom ends",u[1]+u[3],A[1]+A[3])
print(("FAIL " if bad else "PASS ")+n+": "+("; ".join(bad) if bad else "all edges meet")+"  "+" | ".join(sys.argv[3:]))
P
}
thirds() { local a r=(); for a in maximize firstThird centerThird lastThird firstTwoThirds lastTwoThirds topThird middleThird bottomThird; do do_ $a 1.1; r+=("$(fr $T "$W")"); done; meets "$1" "${r[@]}"; }
quit || force; start >/dev/null; closewin; back; thirds "1920 wide"
for s in "2560 1440" "1280 800" "1366 768"; do bin/vdisplay $s > /tmp/v.txt & V=$!; sleep 4; back; do_ nextDisplay 1.3; echo "$s: $(fr $T "$W")"; puppet screens | tail -1; thirds "$s"; kill $V; wait $V 2>/dev/null; sleep 3; done; back
