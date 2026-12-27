# The weather for a place as people write it.
section "a city typed in Settings"
defaults delete $D weatherCity 2>/dev/null; defaults delete $D weather.place 2>/dev/null
city() { # TYPED WANTED-NAME WANTED-REGION-OR-COUNTRY
  local f was now; was=$(place); dump; f=$(python3 "$Z/cardax.py" field City); [ -n "$f" ] && puppet click $f 3; sleep 0.2; puppet type "$1"; sleep 4.5; now=$(place); dump
  local row; row=$(python3 "$Z/cardax.py" near ${f#* }); judge "“$1” is $2, $3" "$([ -n "$f" ] && echo 1 || echo 0)" "$(both "$(no "$(is "$was" "$now")")" "$(has "$row" "$1")")" "$(both "$(has "$now" "$2")" "$(has "$row" "$2")" "$(has "$row" "$3")")" "$was -> $now | the row: $row"
}
lay "weather:w,date:m"; settings Widgets >/dev/null; bring City
city "HCMC" "Ho Chi Minh City" "Vietnam"; city "LA" "Los Angeles" "California"; city "TP Hồ Chí Minh" "Ho Chi Minh City" "Vietnam"; shot typed-tp
city "Bronx, NY" "Bronx" "New York"; city "Perth" "Perth" "Australia"
nosettings; quit; defaults write -g AppleLocale en_GB; defaults delete $D weather.place 2>/dev/null; defaults delete $D weatherCity 2>/dev/null
section "the same on a Mac of the United Kingdom"
lay "weather:w,date:m"; settings Widgets >/dev/null; bring City; city "Newcastle" "Newcastle" "England"; city "Perth" "Perth" "Scotland"; city "HCMC" "Ho Chi Minh City" "Vietnam"; shot typed-uk
nosettings; quit; defaults write -g AppleLocale en_US; defaults delete $D weather.place 2>/dev/null; defaults delete $D weatherCity 2>/dev/null
