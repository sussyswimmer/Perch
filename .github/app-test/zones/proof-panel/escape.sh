section "3 Escape"
closewin; back; echo "front $(puppet front)"
hoverpill; yes_ "resting on the notch opens the panel" isopen; puppet key esc; sleep 0.9; yes_ "Escape closes it with another app in front" closed; sleep 1.5; yes_ "it stays closed while the pointer rests" closed
puppet move 975 16 4; sleep 0.8; yes_ "and while the pointer moves about on the notch" closed; panel escape-closed; away; hoverpill; yes_ "it opens again after leaving" isopen
puppet key esc; sleep 0.9; yes_ "closed again" closed; puppet click 960 14; sleep 0.9; yes_ "a click opens it without leaving" isopen; panel escape-click; puppet key esc; sleep 0.9; yes_ "Escape after the click" closed; away; echo "front $(puppet front)"
puppet key ctrl+opt+n; sleep 0.9; yes_ "its key opens it" isopen; puppet key esc; sleep 0.9; yes_ "Escape closes what the key opened" closed
echo "--- without Accessibility"
quit; sudo rm -f /tmp/tcc-perch.db; tcc() { sudo sqlite3 -cmd ".timeout 8000" "$SYS" "$1"; }; tcc "attach '/tmp/tcc-perch.db' as t; create table t.a as select * from access where client='dev.perch.Perch'"; tcc "delete from access where client='dev.perch.Perch' and service in ('kTCCServiceAccessibility','kTCCServiceListenEvent','kTCCServicePostEvent')"; sudo killall tccd; killall tccd; sleep 1
tcc "select service,auth_value from access where client='dev.perch.Perch'" | tr '\n' ' '; echo; start; sleep 1; closewin; shot no-access-start; back; away
for i in 1 2; do hoverpill; isopen && echo "opens by resting"; puppet key esc; sleep 1; isopen && note "round $i: Escape does nothing, as the list says" || note "round $i: Escape closed it"; away; done
puppet key ctrl+opt+n; sleep 1; yes_ "without Accessibility the key opens the panel" isopen; puppet key esc; sleep 1; yes_ "and Escape closes it" closed; away
shot no-access-after; puppet windows | grep -iv "Perch\|Dock\|Window Server\|Control Center\|TextEdit\|Finder" | head; tcc "select service,auth_value from access where client='dev.perch.Perch' and service like '%Event%'" | grep . && fail "macOS was asked for the keys" || pass "nobody asked for Input Monitoring"
quit; tcc "attach '/tmp/tcc-perch.db' as t; insert or replace into access select * from t.a"; tcc "select count(*), sum(auth_value=2) from access where client='dev.perch.Perch'"; sudo killall tccd; killall tccd; sleep 1; start; closewin; back
