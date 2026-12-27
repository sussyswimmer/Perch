section "8 the first steps"
lay() { python3 - "$SUP/layout.json" <<'P'
import json, sys
d = json.load(open(sys.argv[1])); s = d["spaces"][0]; f = lambda t: t["kind"] + (":" + t["path"].split("/")[-1].replace(".app", "") if t.get("path") else "")
print(" ".join(f(t) for t in s["tiles"]), "|| look", json.dumps(s.get("look"), sort_keys=True)[:260])
P
}
card() { puppet clickon "$1" --role AXButton >/dev/null || echo "no card $1"; sleep 0.6; }
wipe; start; quit; defaults delete $D didFirstRun; start --fresh; until_ 45 sh -c 'puppet windows Perch | grep -q Welcome' || fail "no first steps"; sleep 1.5; shot first-1; L0=$(lay); echo "   before: $L0"
card "Deep Work"; C Continue AXButton 1.4; L1=$(lay); echo "   Deep Work: $L1"; [ "$L1" != "$L0" ] && pass "Deep Work changes the dock" || fail "Deep Work changes nothing"
C Back AXButton 1.2; shot first-back; card "As it is"; C Continue AXButton 1.4; shot first-as-it-is; is "As it is, after Back" "$(lay)" "$L0"
C Back AXButton 1; card Daybreak; C Continue AXButton 1.4; L2=$(lay); echo "   Daybreak alone: $L2"; C Back AXButton 1; card "Deep Work"; C Continue AXButton 1.4; C Back AXButton 1; card Daybreak; C Continue AXButton 1.4; shot first-daybreak; is "Daybreak after Deep Work" "$(lay)" "$L2"
C Continue AXButton 1.2; shot first-3; closewin; quit; start; closewin
