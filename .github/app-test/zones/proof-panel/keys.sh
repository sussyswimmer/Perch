section "2 keys stay out of the history"
closewin; quit; rm -rf "$SUP/Clips"; defaults write $D clips.enabled -bool true; start; closewin; back
nt text "before the keys"; sleep 1.2; nt shapes /tmp/shapes.txt | tail -1; nt hidden /tmp/hidden.txt | tail -1
i=0; while IFS= read -r t; do nt text "$t"; sleep 1; done > /dev/null <<'T'
An ordinary paragraph about birds: they sit on the branch, and in the evening they fly away. It has a task-list and a risk-free offer.
https://example.com/blog/2026/12/how-to-make-a-risk-and-task-overview-that-everybody-in-the-team-can-read?ref=letter&utm_source=x
615b3633d4b1a7e0c9f8e7d6c5b4a39281706f5e
6f1c2b1e-8d43-4a5e-9a51-0c7d2f3e4b5a
eyes-on-the-prize-and-other-long-words-with-dashes-in-the-middle-of-them-all
Your order number is SK1234567890 and the booking code is AKIAMARU.
let token = readToken(from: keychain) // no key in here
T
sleep 1; cp "$IDX" /tmp/keys-index.json; clips 14
python3 - /tmp/keys-index.json "$SUP/Clips" <<'P'
import json, sys, glob
t = [c.get("text") or "" for c in json.load(open(sys.argv[1]))["clips"]]; files = [open(f, errors="ignore").read() for f in glob.glob(sys.argv[2] + "/*.txt")]
shapes = open("/tmp/shapes.txt").read().split("\x01"); hidden = open("/tmp/hidden.txt").read().split("\x01"); every = "\n".join(t + files)
bad = [i for i, s in enumerate(shapes) if s in every]; print("PASS" if not bad else "FAIL", len(shapes), "keys copied by themselves; in the history, by number:", bad)
bad = [i for i, s in enumerate(hidden) if s in every]; print("PASS" if not bad else "FAIL", len(hidden), "keys inside other text; in the history, by number:", bad)
want = ["An ordinary", "https://example.com/blog", "615b3633", "6f1c2b1e", "eyes-on", "Your order", "let token", "before the keys"]; gone = [w for w in want if not any(x.startswith(w) for x in t)]
print("PASS" if not gone else "FAIL", len(want), "texts without a key; missing from the history:", gone)
P
hoverpill; tab Clipboard; panel keys; away
