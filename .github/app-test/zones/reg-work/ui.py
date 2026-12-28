# Reads the tree of Perch's windows from stdin.
# rows : "1|path|reason" for each row with a checkbox.   sheet : the lines of the question.   note RE : the first text that matches
import re, sys
t = sys.stdin.read().split("\n")
def val(l):
    m = re.search(r'value="(.*?)"(?: help=.*)? (?:DISABLED )?\[', l) or re.search(r'value="(.*)', l)
    return m[1] if m else ""
cmd = sys.argv[1]
if cmd == "rows":
    i = 0
    while i < len(t):
        if "AXCheckBox" in t[i]:
            on = "1" if 'value="1"' in t[i] else "0"; off = "-" if "DISABLED" in t[i] else ""
            texts = []; j = i + 1
            while j < len(t) and "AXStaticText" in t[j] and len(texts) < 5: texts.append(val(t[j])); j += 1
            path = next((x for x in texts if x[:1] in "~/" and x), "")
            if path:
                after = texts[texts.index(path) + 1:]
                size = re.compile(r"^(–|Zero KB|[\d.,]+ (bytes|KB|MB|GB))$")
                print("%s|%s|%s|%s" % (on + off, path, " ".join(x for x in after if not size.match(x)), next((x for x in after if size.match(x)), "")))
            i = j
        else: i += 1
elif cmd == "sheet":
    at = next((n for n, l in enumerate(t) if "AXSheet" in l), None)
    if at is None: sys.exit(1)
    depth = len(t[at]) - len(t[at].lstrip())
    for l in t[at + 1:]:
        if l.strip() and len(l) - len(l.lstrip()) <= depth: break
        if "AXStaticText" in l: print(val(l))
elif cmd == "note":
    for l in t:
        if "AXStaticText" in l and re.search(sys.argv[2], val(l)): print(val(l)); break
    else: sys.exit(1)
