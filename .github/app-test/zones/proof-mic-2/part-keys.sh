# Temporary: the key to speak: held as always, while Perch is busy, with the let-go shown to Perch and not shown.
setup() {
  section "ready, macOS $OSV"
  quit; for s in ListenEvent PostEvent; do tccutil reset $s dev.perch.Perch; done | sort -u; echo "  Perch has Accessibility alone, as with everybody"
  defaults write com.apple.HIToolbox AppleFnUsageType -int 0; defaults write $D dictation.enabled -bool true; defaults write $D swoop.enabled -bool true; defaults write $D swoop.talk -bool true; caffeinate -dis & CAFF=$!
  loopback
  SAY="elephant piano garden coffee mountain bicycle camera umbrella jacket guitar rocket candle sugar island parrot hammer basil dolphin kitchen winter orange pencil window tiger helmet ticket blanket carpet engine basket button rabbit lantern pumpkin saddle trumpet violin"
  for w in $SAY; do say -o "$W/$w.aiff" "Please bring the $w tomorrow."; done; echo "sentences: $(ls "$W"/*.aiff | wc -l)"
  guard 400 "$P" --speech-fetch "$HOME/speech" > "$W/fetch.txt" 2>&1; tail -2 "$W/fetch.txt"; mkdir -p "$SUP/Speech"; cp -Rc "$HOME/speech/parakeet-ultra-1" "$SUP/Speech/" || fail "no speech model, what follows says nothing"
  echo > "$W/page.txt"; rm -rf ~/Library/Saved\ Application\ State/com.apple.TextEdit.savedState; open -a TextEdit "$W/page.txt"; mic watch "$EV" & WATCH=$!; mic live "$LV" & LIVE=$!; sleep 1; echo "microphone before Perch: $(live)"
}
finish() { section "end"; kill $WATCH $LIVE $CAFF; quit; keep; echo "let-gos that Perch noticed by itself: $(grep -c "let go unseen" "$OUT/perch-err.log")"; crashes; grep -v "let go unseen" "$OUT/perch-err.log" | tail -5; tally "$1"; }
# group KEY-OF-DICTATION KEY-OF-SWOOP : Perch anew with these keys
group() { section "Dictation by $1, Swoop by $2"; quit; keep; defaults write $D dictation.key "$1"; defaults write $D swoop.talkKey "$2"; text; begin; pkill -x KeyboardSetupAssistant; text; echo "  in front: $(front)"; }
# usual KEY [20] : the first words of a new Perch, then the other lengths, and a let-go that Perch is not shown
usual() { held "Dictation $1, the first words after the start" $1 3; held "Dictation $1" $1 0.5; [ -n "${2:-}" ] && SHOT=dictation-$1 held "Dictation $1" $1 20; lost "Dictation $1" $1 3 gone; held "Dictation $1 after it" $1 3; }
# late NAME KEY before|after HOLD BUSY over|free : Perch's main thread is busy when the key goes down (before) or from just after that (after).
# over: it was a hold, so nothing stays open. free: it was a tap, so it goes on without the key until Return
late() {
  local ready from to happened right=0 s0 free t what u seen; text && ready=1 || ready=0; ready=$(both $ready "$(is "$(bubble)" none)" "$(is "$(live)" off)"); s0=$(sentences); next; FACE=pill
  mic late "$2" "$(pid)" "$3" "$4" "$5" > "$W/held.txt"; DOWN=$(part down); UP=$(last up); from=$(part busy); to=$(awk '/^busy/ {print $4}' "$W/held.txt"); sleep 1.6
  ON=$(onat "${DOWN:-0}"); GOES=$(offat "$ON"); u=$(calc "$UP-$DOWN"); free=$(since "${DOWN:-0}" | grep -q "pill Listening.*press Return" && echo 1 || echo 0)
  seen=$(since "${DOWN:-0}" | grep " pill " | grep -qv " pill none" && echo 1 || some "$ON") # Perch did hear of the key
  # What makes the test one: counted by Perch's main thread alone, the hold is a tap and the tap is a hold.
  if [ "$6" = over ]; then
    what="$(calc "$UP-${to:-0}") s from the end of that to the let-go"; happened=$(both "$(some "$to")" "$seen" "$(within "$u" 0.5 9)" "$(within "$(calc "$UP-${to:-0}")" -9 0.26)" "$(within "$(calc "$DOWN-${from:-0}")" 0 9)")
    [ -n "$SHOTL" ] && shot "$SHOTL"; right=$(both "$(no $free)" "$(is "$(live)" off)" "$(is "$(bubble)" none)")
    what="$what, microphone $([ -n "$ON" ] && echo "on $(calc "${GOES:-$(now)}-$ON") s, off $([ -n "$GOES" ] && calc "$GOES-$UP" || echo NEVER) s after the let-go" || echo "not on at all")"
  else
    what="$(calc "${to:-0}-$DOWN") s from the press to the end of that"; happened=$(both "$(some "$to")" "$seen" "$(within "$u" 0 0.28)" "$(within "$(calc "${to:-0}-$DOWN")" 0.45 9)" "$(within "$(calc "$UP-${from:-0}")" 0 9)")
    [ -n "$SHOTL" ] && shot "$SHOTL"; right=$(both $free "$(is "$(live)" on)"); afplay "$W/$WORD.aiff"; sleep 0.3; t=$(now); puppet key return; waitev "$t" 15 " pill (Done|Copied|none)"; sleep 0.8; right=$(both $right "$(is "$(live)" off)" "$(is $(( $(sentences)-s0 )) 1)"); what="$what, sentences after Return $(( $(sentences)-s0 )), $WORD"
  fi
  judge "$1" "$ready" "$happened" "$right" "down $u s, Perch busy from $(calc "${from:-0}-$DOWN") to $(calc "${to:-0}-$DOWN") s after the press, $what, went on without the key $free, $(since "${DOWN:-0}" | grep ' pill ' | cut -d' ' -f3- | tr '\n' ';' | cut -c1-200)"
  [ "$(live)" = off ] && [ "$(bubble)" = none ] || { puppet key esc; sleep 0.8; echo "  still open, now ended with Esc: microphone $(live)"; }; quiet
}
hands() { # hands NAME HOW END NEW : a tap, a sentence, a while, then END. NEW: let-gos that Perch noticed by itself
  local t u0 s0 i on=1 end late k ready u1; next; text && ready=1 || ready=0; ready=$(both $ready "$(is "$(live)" off)"); FACE=pill; u0=$(unseen); s0=$(sentences); t=$(now); touch "$W/held"; mic hold rightCommand "$W/held" "$2" "$(pid)" > "$W/held.txt" & k=$!
  sleep 0.13; rm -f "$W/held"; wait $k; DOWN=$(part down); UP=$(last up); sleep 0.8; afplay "$W/$WORD.aiff"
  for i in 1 2 3 4 5 6; do sleep 0.5; [ "$(live)" = on ] && bubble | grep -q "Listening.*Return" || on=0; done
  local what=$(did "$2") said="$(tell)"; u1=$(unseen); end=$(now); $3; waitev "$end" 15 " pill (Done|Copied|none)"; sleep 0.7; late=$(offat "$end"); [ -n "$late" ] && late=$(calc "$late-$end")
  judge "a tap goes on without the key, $1" "$(both $ready "$(within "$(calc "$UP-$DOWN")" 0 0.28)" "$(some "$(onat "${DOWN:-0}")")")" "$what" "$(both $on "$(some "$late")" "$(is $((u1-u0)) "$4")" "$(is $(( $(sentences)-s0 )) 1)")" "${said}down $(calc "$UP-$DOWN") s, on all the while $on, noticed by itself $((u1-u0)), microphone off ${late:-NEVER} s after the end, sentences $(( $(sentences)-s0 )), $WORD, $(since "$t" | grep " pill " | cut -d' ' -f3- | tr '\n' ';' | cut -c1-220)"; quiet || puppet key esc
}
again() { touch "$W/held"; mic hold rightCommand "$W/held" - > "$W/held2.txt" & sleep 0.13; rm -f "$W/held"; wait $!; }
# speak NAME KEY SECONDS HOW : the same with Swoop, which writes the words down as a request and then says that it has no key
speak() {
  local w=- asked max=0.7 n=0 got=1 want=1; case "$3" in 0.5) want=0 ;; *) next; w=$WORD ;; esac; case "$4" in *gone) max=1.2; n=1 ;; esac; FACE=box; [ $want = 0 ] && WAIT=2; take "$2" "$3" "$4" "$w"; unset WAIT
  asked=$(since "$T" | grep -c " box .*needs a key"); [ $want = 1 ] && got=$(puppet find "$w" 2>/dev/null | grep -i "bring" | head -1 | cut -c1-120)
  judge "Swoop $1, held $3 s, $4" "$(idle)" "$(both "$LISTENED" "$(some "$OFF")" "$(some "$ON")" "$(did "$4")")" "$(both "$(within "${LATE:-99}" -0.03 $max)" "$(within "${MICOFF:-99}" -0.03 $max)" "$(is $NEW $n)" "$(is "$asked" $want)" "$(some "$got")" "$(is "$(live)" off)")" "$(tell)$WHY; asked $asked times: $got"
  over; FACE=pill
}
swoopkey() { settings Swoop > /dev/null; sleep 0.8; speak "$1" "$1" 3 -; [ -n "${2:-}" ] && { speak "$1" "$1" 0.5 -; SHOT=swoop-$1 speak "$1" "$1" 20 -; }; speak "$1" "$1" 3 gone; speak "$1 after it" "$1" 3 -; closewin; }
# another user takes over while Swoop's key is held: the microphone goes off then, not with the let-go, and nothing is asked
taken() {
  local at asked; settings Swoop > /dev/null; sleep 0.8; FACE=box; WAIT=3; SHOT=another-user take "$1" 5 away -; unset WAIT; at=$(part away); asked=$(since "$T" | grep -cE " box .*(Writing|needs a key)")
  judge "Swoop $1, another user takes over" "$(idle)" "$(both "$LISTENED" "$(some "$ON")" "$(did away)" "$(within "$(calc "$at-${ON:-0}")" 0.5 9)" "$(within "$(calc "$UP-${at:-0}")" 2 9)")" "$(both "$(within "$(calc "${GOES:-9999999999}-$at")" -0.2 1)" "$(is "$asked" 0)" "$(is "$(live)" off)")" "microphone off $([ -n "$GOES" ] && calc "$GOES-$at" || echo NEVER) s after that, $(calc "$UP-$at") s before the let-go, asked $asked times; $WHY"; over; FACE=pill; closewin
}
revoke() { sleep 2; tccutil reset Accessibility dev.perch.Perch > "$W/tcc.txt" 2>&1; now > "$W/revoked"; }
allow() {
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,csreq,policy_id,indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) VALUES('kTCCServiceAccessibility','dev.perch.Perch',0,2,3,1,NULL,NULL,NULL,'UNUSED',NULL,0,$(date +%s));" 2>&1 | head -2
  sudo killall tccd 2>/dev/null; killall tccd 2>/dev/null; sleep 2
}
# forbidden pill|box KEY : Accessibility is taken away while the key is held. The microphone goes off within a few seconds, the key still down, and nothing is asked or written
forbidden() {
  local at asked s0 ready=1; rm -f "$W/revoked"; if [ "$1" = box ]; then settings Swoop > /dev/null; sleep 0.8; else text || ready=0; fi; FACE=$1; s0=$(sentences); DURING=revoke; WAIT=3; SHOT=without-accessibility-$1 take "$2" 11 - -; DURING=:; unset WAIT; at=$(cat "$W/revoked" 2>/dev/null); asked=$(since "$T" | grep -cE " $1 .*(Writing|needs a key|Done)")
  judge "Accessibility taken away while $([ $1 = box ] && echo Swoop || echo Dictation) listens, $2" "$(both $ready "$(idle)")" "$(both "$LISTENED" "$(some "$ON")" "$(some "$at")" "$(within "$(calc "$UP-${at:-0}")" 6 12)")" "$(both "$(within "$(calc "${GOES:-9999999999}-$at")" -1 3)" "$(is "$asked" 0)")" "$(head -1 "$W/tcc.txt"); microphone off $([ -n "$GOES" ] && calc "$GOES-$at" || echo NEVER) s after that, $(calc "$UP-$at") s before the let-go, asked or written $asked times; $WHY"; over; FACE=pill; [ $1 = box ] && closewin; allow
}
