section "where the bar takes clicks"
hits() { echo "-- $1: $(puppet windows Perch | grep 'layer 20 ' | sed 's/.*\[/[/')  first tile $(edge)"; dk hits 1035; dk hits 1006; }
quit; rm -f "$F"; start; closewin; idle; hits "first-run dock"; shot hits-0 0 900 1920 180
m "$(edge)" "Add Spacer"; hits "one more tile, at once"; sleep 2; hits "2 s later"; shot hits-1 0 900 1920 180; mi "$(edge)"
m "$(edge)" "Add Link"; puppet type "example.com"; puppet key return; sleep 1.5; hits "and a link"; sleep 3; hits "3 s later"; shot hits-2 0 900 1920 180; mi "$(edge)"; idle; mi "$(edge)"; idle; mi "$(tp ^Notes$)"; mi "$(tp ^Notes$)"
m "$(tp ^Spacer)" "Remove Spacer"; hits "one less"; mi "$(tp ^Notes$)"; mi "$(tp ^Notes$)"; mi "$(edge)"; hits "after the menus"
note "the same place, twice in a row"; P=$(tp ^Notes$); for i in 1 2 3 4; do puppet rclick $P; sleep 0.6; dk items | cut -c1-60; dk hits 1035; puppet key esc; sleep 0.4; done; dk hits 1035
restart; closewin; idle; hits "after a restart"; mi "$(edge)"
