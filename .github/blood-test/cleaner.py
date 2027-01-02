# Temporary: reads what puppet says about the window of Perch Cleaner, for cleaner.sh.
#   at FILE NAME [ROLE]      the middle of the thing with that name, and on, off or dead (cannot be pressed)
#   rows FILE                the rows of the list: group, name, ticked or not, with tabs between
#   next FILE DONE           the first group that has ticks or may have, but for the closed ones in DONE (a|b): how often its box
#                            is pressed to empty it, and its name
#   sheet FILE all|some LINE...   the lines of the question. Right only when each of them is one of LINE, as many as its title
#                            says, and with "all" every LINE is there
#   cli FILE PREFIX          the rows of --cleanup-dry-run or --leftovers-test whose path begins so: ticked, path, name
#   diff TREE CLI            how the groups of the list differ from the rows of --cleanup-dry-run
#   make DIR N | count DIR N      N small files, and where they are now: in DIR or in the Trash, whole or not
import json, os, re, sys
TITLES = {"appCaches": "App caches", "systemCaches": "System caches", "appLogs": "App logs", "crashReports": "Crash reports", "systemLogs": "System logs",
          "brokenSettings": "Broken settings files", "brokenStartup": "Broken startup items", "leftovers": "Leftovers of deleted apps", "xcode": "Xcode",
          "developer": "Developer caches", "homebrew": "Homebrew", "backups": "iPhone and iPad backups", "iosUpdates": "Old iOS updates",
          "mailDownloads": "Mail downloads", "installers": "Old installers", "trash": "Trash", "purgeable": "Purgeable space"}

def nodes(path):
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r'( *)(AX[^ "]*)(?: "([^"]*)")?(?: desc="([^"]*)")?(?: value="([^"]*)")?(.*)$', line.rstrip("\n"))
        if not m: continue
        box = re.search(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", m[6]); x, y, w, h = map(int, box.groups()) if box else (0, 0, 0, 0)
        yield dict(deep=len(m[1]), role=m[2].split("/")[0], title=m[3] or "", desc=m[4] or "", value=m[5] or "", dead=" DISABLED" in m[6],
                   press="AXPress" in m[6], x=x + w // 2, y=y + h // 2)
def name(n): return n["title"] or n["desc"]

def at(path, want, role=""):
    # A button of Perch that is off is read out as a group, without the role of a button.
    fits = lambda n: not role or n["role"] == role or (role == "AXButton" and n["role"] == "AXGroup" and n["dead"])
    found = [n for n in nodes(path) if name(n) == want and fits(n)]
    found.sort(key=lambda n: (not n["press"], not n["dead"]))
    if not found: return 1
    n = found[0]; print(n["x"], n["y"], "dead" if n["dead"] or not (n["press"] or n["role"] == "AXTextField") else "on" if n["value"] == "1" else "off"); return 0

def groups(path):
    # The box of a group stands before its name, so it is taken back from the group above.
    out = []; last = None
    for n in nodes(path):
        head = re.match(r"(.*), (open|closed)$", name(n)) if n["press"] else None
        if head and head[1] in TITLES.values():
            box = None
            if out and out[-1]["rows"] and name(out[-1]["rows"][-1]) == head[1]: box = out[-1]["rows"].pop()
            elif last is not None and name(last) == head[1]: box = last
            out.append(dict(name=head[1], open=head[2] == "open", box=box, rows=[]))
        elif n["role"] == "AXCheckBox":
            if out: out[-1]["rows"].append(n)
            else: last = n
    return out

def rows(path):
    for g in groups(path):
        if not g["open"]: print(g["name"], "(closed)", "on" if g["box"] and g["box"]["value"] == "1" else "?", sep="\t")
        for n in g["rows"]: print(g["name"], name(n), "on" if n["value"] == "1" else "off", sep="\t")
    return 0

def next_one(path, done):
    for g in groups(path):
        if g["box"] is None or g["box"]["dead"]: continue
        if g["box"]["value"] == "1": print(1, g["name"]); return 0
        if any(n["value"] == "1" for n in g["rows"]) or (not g["open"] and g["name"] not in done): print(2, g["name"]); return 0
    return 1

def sheet(path, how, own):
    inside = None; said = []; title = ""
    for n in nodes(path):
        if inside is not None and n["deep"] <= inside: break
        if inside is None:
            if re.match(r"Move \d+ items? to the Trash\?$", name(n)): inside = n["deep"]; title = name(n)
            continue
        said.append(n["desc"] or n["title"] or n["value"])
    if inside is None: print("no question is there"); return 1
    size = re.compile(r"(\u2013|Zero KB|1 byte|[\d.,]+ (bytes|KB|MB|GB|TB))$|(At most )?[\d.,]+ \w+ in all\. It stays in the Trash until you empty it\.$")
    lines = [t for t in said if t and t != title and t not in ("Cancel", "Move to Trash") and not size.match(t)]
    print(title); [print(t) for t in lines]
    strange = [t for t in lines if t not in own]; missing = [t for t in own if t not in lines]; wanted = int(title.split()[1])
    for t in strange: print("not made by this check:", t)
    if how == "all": [print("ticked and not in it:", t) for t in missing]
    if len(lines) != wanted: print("the title says %d, the lines are %d" % (wanted, len(lines)))
    return 1 if strange or (how == "all" and missing) or len(lines) != wanted or not lines else 0

def cli(path, prefix):
    for r in json.load(open(path)):
        if r["path"].startswith(prefix): print("on" if r["chosen"] else "off", r["path"], r["title"], sep="\t")
    return 0

def diff(tree, path):
    told = {}
    for r in json.load(open(path)): told.setdefault(TITLES.get(r["category"], r["category"]), []).append(r["title"])
    for g in groups(tree):
        here = [name(n) for n in g["rows"]]; there = told.pop(g["name"], [])
        if not g["open"]: print("%s: closed here, %d rows there" % (g["name"], len(there))); continue
        a = sorted(t for t in here if t not in there); b = sorted(t for t in there if t not in here)
        print("%s: %d rows here, %d there%s" % (g["name"], len(here), len(there), "; only here %s, only there %s" % (a, b) if a or b else ""))
    for g, t in told.items(): print("%s: only there, %d rows" % (g, len(t)))
    return 0

def content(i): return (("perch-check-%05d\n" % i) * 256)[:4096]
def make(folder, n):
    os.makedirs(folder)
    for i in range(n): open("%s/perch-check-%05d" % (folder, i), "w").write(content(i))
    return 0
def count(folder, n):
    bin = os.path.expanduser("~/.Trash"); left = moved = bad = twice = 0
    for i in range(n):
        f = "perch-check-%05d" % i; here, there = os.path.exists(f"{folder}/{f}"), os.path.exists(f"{bin}/{f}")
        left += here; moved += there; twice += here and there
        for p in [f"{folder}/{f}"] * here + [f"{bin}/{f}"] * there: bad += open(p).read() != content(i)
    print(left, moved, n - left - moved + twice, bad + twice); return 0

a = sys.argv[1:]
sys.exit({"at": lambda: at(*a[1:]), "rows": lambda: rows(a[1]), "next": lambda: next_one(a[1], a[2].split("|")), "sheet": lambda: sheet(a[1], a[2], a[3:]), "cli": lambda: cli(a[1], a[2]),
          "diff": lambda: diff(a[1], a[2]), "make": lambda: make(a[1], int(a[2])), "count": lambda: count(a[1], int(a[2]))}[a[0]]())
