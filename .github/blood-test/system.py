"""Temporary: used by system.sh.
snap FILE                the settings of macOS that Perch might touch, as they are now
diff A B C [KEY...]      what changed from B to C. What changed from A to B too is the doing of macOS, and so is its
                         bookkeeping. The KEYs may change. Says "nothing" when that was all
map                      what the keys of the keyboard are changed to, as "caps>f18 f19>f20", or "empty"
keys                     the recorded keys of the tools, as one line of JSON
"""
import json, plistlib, re, subprocess, sys

PLACES = [("com.apple.finder",), ("com.apple.dock",), ("NSGlobalDomain",), ("com.apple.TextEdit",), ("com.apple.WindowManager",),
          ("com.apple.symbolichotkeys",), ("com.apple.screencapture",), ("com.apple.HIToolbox",),
          ("-currentHost", "NSGlobalDomain"), ("-currentHost", "com.apple.coreservices.useractivityd")]
# What Finder, the Dock and others note for themselves: counters, times, places of windows, what was used last.
OWN = re.compile(r"^(mod-count|recent-apps|trash-full|loc|region|version|NS(Window Frame|SplitView|Toolbar|Linguistic|OSPLast|Nav|Status).*|NavPanel.*"
                 r"|AK.*|FXRecent.*|RecentMove.*|GoToField.*|LastTrashState|FXDesktop.*|FK_.*|.*([Ll]ast|[Tt]ime|[Dd]ate|[Ss]tamp).*)$")
NAMES = {30064771129: "caps", 30064771181: "f18", 30064771182: "f19", 30064771183: "f20", 30064771296: "left-ctrl"}


def read(*place):
    out = subprocess.run(["defaults", *place[:-1], "export", place[-1], "-"], capture_output=True).stdout
    try:
        return plistlib.loads(out)
    except Exception:
        return {}


def plain(key, value):
    # The Dock writes its apps anew with other numbers, so only their names count.
    if key.startswith("persistent-") and isinstance(value, list):
        value = [(one.get("tile-data") or {}).get("file-label") for one in value]
    return json.dumps(value, default=str, sort_keys=True)


def snap(path):
    json.dump({" ".join(p): {k: plain(k, v) for k, v in read(*p).items()} for p in PLACES}, open(path, "w"))


def changed(a, b):
    return {(p, k): (a[p].get(k), b[p].get(k)) for p in a for k in {*a[p], *b[p]} if a[p].get(k) != b[p].get(k)}


def diff(a, b, c, *free):
    a, b, c = (json.load(open(x)) for x in (a, b, c))
    if not all(b[p] for p in ("com.apple.finder", "com.apple.dock", "NSGlobalDomain")):
        return "no settings could be read"
    noise, out = changed(a, b), []
    for (place, key), (old, new) in sorted(changed(b, c).items()):
        line = f"{place} {key}: {(old or 'not set')[:60]} > {(new or 'not set')[:60]}"
        if (place, key) in noise or OWN.match(key) or key in free:
            print("  " + line, file=sys.stderr)
        else:
            out.append(line)
    return "; ".join(out) or "nothing"


def key_map():
    said = subprocess.run(["hidutil", "property", "--get", "UserKeyMapping"], capture_output=True, text=True).stdout
    pairs = []
    for one in re.findall(r"\{([^}]*)\}", said):
        n = {k: int(v) for k, v in re.findall(r"HIDKeyboardModifierMapping(Src|Dst)\D+(\d+)", one)}
        pairs.append(">".join(NAMES.get(n.get(k), str(n.get(k))) for k in ("Src", "Dst")))
    return " ".join(sorted(pairs)) or "empty"


def keys():
    value = read("dev.perch.Perch").get("tools.keys")
    if value is None:
        return "not set"
    # A list of keys that were taken away says nothing while it is empty.
    return json.dumps({k: v for k, v in json.loads(value).items() if v}, sort_keys=True, separators=(",", ":"))


what, rest = sys.argv[1], sys.argv[2:]
if what == "snap":
    snap(rest[0])
else:
    print({"diff": diff, "map": key_map, "keys": keys}[what](*rest))
