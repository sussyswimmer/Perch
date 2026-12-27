section "8 the calendar"
day() { date -v"$1"d +%Y-%m-%d; }
nt events add "Late evening|$(day +1) 22:00|$(day +2) 03:00" "Afternoon|$(day +2) 14:00|$(day +2) 15:00" "Before ten|2027-03-13 10:00|2027-03-13 11:00" "Spring ten|2027-03-14 10:00|2027-03-14 11:00" "Spring one|2027-03-14 01:00|2027-03-14 01:45" "Autumn ten|2027-11-07 10:00|2027-11-07 11:00" "Autumn two|2027-11-07 13:00|2027-11-07 14:00" | tail -1 | cut -c1-200
B() { C "$1" AXButton 0.9; }
hoverpill; tab Calendar; sleep 1; panel cal-today; B "The day after"; B "The day after"; panel cal-overnight; puppet find "Late evening"; puppet find "Afternoon"
B "The month after"; B "The month after"; B "The month after"; B "March 13, 2027"; panel cal-mar13; B "March 14, 2027"; panel cal-mar14; puppet find "Spring ten"
B "The month after"; B "The month after"; panel cal-may; B "May 31, 2027"; panel cal-may31; for i in 1 2 3 4 5 6; do C "The month after" AXButton 0.4; done; B "November 7, 2027"; panel cal-nov7; puppet find "Autumn ten"; B Today; away
echo "--- a day passes with the calendar in a window of its own"
sudo systemsetup -setusingnetworktime off >/dev/null 2>&1; hoverpill; tab Calendar; B "Open as a window"; away; sleep 0.8; shot day-window
sudo date "$(date +%m%d)2359$(date +%Y).50" >/dev/null; date; sleep 17; date; shot after-midnight; hoverpill; sleep 0.5; panel panel-after-midnight; away
