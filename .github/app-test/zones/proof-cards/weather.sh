# Weather: the city, its country, units, age; and dates and clocks over a change of the time zone.
api() { guard 15 curl -s "https://api.open-meteo.com/v1/forecast?latitude=$1&longitude=$2&current=temperature_2m&temperature_unit=${3:-fahrenheit}" | python3 -c "import json,sys; print(json.load(sys.stdin)['current']['temperature_2m'])"; }
near() { python3 -c "
import re,sys
t=re.search(r'(-?\d+)°', sys.argv[1]); sys.exit(0 if t and abs(int(t[1]) - float(sys.argv[2])) <= 1.6 else 1)" "$1" "$2"; }
helpof() { grep -oE 'help="[^"]*"' /tmp/ax.txt | grep -E ': (Clear|Partly|Cloudy|Fog|Drizzle|Rain|Snow|Showers|Thunder)' | head -1; }
# city WHAT WANTED LAT LON : the tile shows that city with its weather
city() { local g a; dump; g=$(tv weather:w); a=$(api $3 $4 "${5:-fahrenheit}"); case "$g" in "$2 |"*) near "$g" "$a" && pass "$1: $2, about $a | $(helpof)" || fail "$1: $2 but not about $a: $g";; *) fail "$1: wanted $2 (about $a), got: $g";; esac; }
C="weather:w,weather:m,weather:c,date:m,date:c,monthGrid:m,daysLeft:w,dotClock:m,digitalClock:m,numeralClock:c,timeConverter:m"
days() { echo "   date [$(tv date:m)] small [$(tv date:c)] month [$(tv monthGrid:m)] left [$(tv daysLeft:w)] clocks [$(tv dotClock:m)] [$(tv digitalClock:m)] [$(tv numeralClock:c)] [$(tv timeConverter:m)]"; }
# today_ : date, week and clocks on the tiles are what date says
today_() { local d w; dump; d=$(date +%-d); w=$(date +%a | tr a-z A-Z); echo "$(date '+%a %F %T %Z')"; days
  case "$(tv date:m)" in *"$w"*"$d"*) pass "$1: date tile";; *) fail "$1: date tile";; esac; case "$(tv date:c)" in *"$w"*"$d"*) pass "$1: small date";; *) fail "$1: small date";; esac
  case "$(tv monthGrid:m)" in *"$(date '+%A, %B %-d, %Y')"*) pass "$1: month";; *) fail "$1: month";; esac; case "$(tv dotClock:m)" in "$(date +%-I:%M)"*) pass "$1: dot clock";; *) fail "$1: dot clock";; esac
  case "$(tv digitalClock:m)" in "$(date +%-I:%M)"*) pass "$1: digital clock";; *) fail "$1: digital clock";; esac; }
section "the city when none is typed, and dates and clocks, while the time zone changes"
quit; defaults delete $D weatherCity 2>/dev/null; defaults delete $D weather.place 2>/dev/null; defaults delete $D world.cities 2>/dev/null; zone_ Europe/Lisbon; lay "$C"; away; sleep 2; city Lisbon Lisbon 38.72 -9.14
S=$(date +%S); [ $((10#$S)) -gt 40 ] && sleep $((61-10#$S))
zone_ Pacific/Pago_Pago; sleep 3; today_ "Pago Pago"; bar tz-pago; zone_ Pacific/Kiritimati; sleep 3; today_ "Kiritimati after 3 s"; bar tz-kiritimati; over date:m tz-card; away
for z in "Asia/Calcutta|Mumbai|19.07|72.88" "Europe/Kiev|Kyiv|50.45|30.52" "America/St_Johns|St. John's|47.56|-52.71" "America/Argentina/Catamarca|Catamarca|-28.47|-65.78" "Asia/Ho_Chi_Minh|Ho Chi Minh City|10.82|106.63"; do IFS='|' read -r a b c d <<< "$z"; zone_ $a; sleep 5; [ "$(readlink /etc/localtime | sed 's/.*zoneinfo.//')" = $a ] || echo "zone is $(readlink /etc/localtime)"; city $a "$b" $c $d; done; bar tz-last
zone_ GMT; sleep 5; dump; case "$(tv weather:w)" in *"Set a city in Settings"*) pass "GMT: $(tv weather:w)";; *) fail "GMT: $(tv weather:w)";; esac; bar tz-gmt
section "a city typed in Settings"
settings Widgets >/dev/null; bring City || fail "the row City cannot be reached"; dump; F=$(python3 $PZ/cardax.py field City); echo "field at $F"
# typed TEXT WANTED LAT LON
typed() { puppet click $F 3; puppet type "$1"; sleep 4; bring City; dump; F=$(python3 $PZ/cardax.py field City); echo "'$1': $(python3 $PZ/cardax.py near ${F#* })"; [ -z "${2:-}" ] || city "typed $1" "$2" $3 $4; }
typed "Saigon" "Ho Chi Minh City" 10.82 106.63; typed "London, UK" London 51.51 -0.13; shot typed-london 540 60 840 820; typed "Paris, Texas" Paris 33.66 -95.56; typed "Hà Nội" Hanoi 21.03 105.85; typed "東京" Tokyo 35.69 139.69; typed "Xyzzyqq"; typed "Springfield"; shot typed-springfield 540 60 840 820; tv weather:w; R weather.place | cut -c1-900
P1=$(R weather.place | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['latitude'],d['longitude'])"); puppet clickon "Other Places" | cut -c1-100; sleep 0.8; shot places-menu 540 60 1000 900; puppet key down down down return; sleep 4; P2=$(R weather.place | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['latitude'],d['longitude'])")
dump; echo "$P1 -> $P2: $(python3 $PZ/cardax.py near ${F#* }) | $(helpof)"; [ "$P1" != "$P2" ] && city "another Springfield picked" Springfield $P2 || fail "picking another place changed nothing"; shot places-picked 540 60 840 820; nosettings
section "a city kept by 0.18.1, and Celsius in System Settings"
quit; defaults write $D weatherCity -string Paris; J weather.place '{"query":"Paris","name":"Paris","latitude":48.85341,"longitude":2.3488}'; defaults write -g AppleTemperatureUnit -string Celsius; lay "$C"; away; sleep 3; city "Paris of 0.18.1, Celsius" Paris 48.853 2.349 celsius; echo "tile: $(tv weather:w)"; R weather.place | cut -c1-200
case "$(tv weather:w)" in *mph*) pass "wind in mph";; *) fail "wind: $(tv weather:w)";; esac; over weather:m units-card; defaults delete -g AppleTemperatureUnit
section "old weather"
quit; defaults write $D weatherCity -string "Lisbon"; defaults delete $D weather.place 2>/dev/null; lay "$C"; away; sleep 4; dump; echo "fresh: $(tv weather:w)"; bar old-0
leave; echo "127.0.0.1 api.open-meteo.com geocoding-api.open-meteo.com" | sudo tee -a /etc/hosts >/dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; ahead 25200; sleep 14; dump; echo "wide [$(tv weather:w)] medium [$(tv weather:m)]"
case "$(tv weather:w)" in *"7h ago"*) pass "wide tile says 7h ago";; *) fail "wide tile: $(tv weather:w)";; esac; case "$(tv weather:m)" in *"7h ago"*) pass "medium tile says 7h ago";; *) fail "medium tile: $(tv weather:m)";; esac; bar old-7h; over weather:w old-7h-card; dump; G=$(box 200 700 1700 1000); echo "card: $G"; case "$G" in *"7 hours ago"*) pass "card says 7 hours ago";; *) fail "card does not say its age";; esac; away
sudo sed -i '' '/open-meteo/d' /etc/hosts; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder; N1=$(date +%s); for i in $(seq 1 20); do sleep 5; dump; case "$(tv weather:w)" in *ago*) ;; *) break;; esac; done; N2=$(date +%s); case "$(tv weather:w)" in *ago*) fail "still old after $((N2-N1)) s";; *) pass "new weather $((N2-N1)) s after the network came back: $(tv weather:w)";; esac; bar old-back
back_; sleep 3; dump; echo "clock right again: $(tv weather:w)"; quit; defaults delete $D weatherCity; defaults delete $D weather.place; zone_ GMT
