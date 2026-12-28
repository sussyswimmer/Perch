# before FILE | after FILE : what came into the Trash between the two, and its size on the disk. A file with another name outside the Trash
# frees nothing, so it is not counted; one with several names inside counts once.   says "TEXT" FILE : is the size in TEXT that size?
import json, os, re, sys
home = os.path.expanduser("~/.Trash")
def entries(): return {n: os.lstat(os.path.join(home, n)).st_ino for n in os.listdir(home)}
if sys.argv[1] == "before": json.dump(entries(), open(sys.argv[2], "w"))
elif sys.argv[1] == "after":
    old = json.load(open(sys.argv[2])); seen = {}; total = 0
    for n, ino in sorted(entries().items()):
        if old.get(n) == ino or n == ".DS_Store": continue
        size = 0; top = os.path.join(home, n)
        files = [top] if os.path.islink(top) or not os.path.isdir(top) else [os.path.join(d, x) for d, ds, fs in os.walk(top) for x in fs + ds]
        for f in files:
            s = os.lstat(f)
            if s.st_nlink > 1 and not os.path.isdir(f):
                k = seen.setdefault(s.st_ino, [0, s.st_nlink, s.st_blocks * 512]); k[0] += 1
            else: size += s.st_blocks * 512
        total += size; print("  %12d %r" % (size, n))
    linked = sum(b for c, l, b in seen.values() if c >= l); print("  files with several names, all in the Trash: %d; others, not counted: %d" % (linked, sum(b for c, l, b in seen.values() if c < l)))
    print("total %d" % (total + linked))
else:
    m = re.search(r"([\d.,]+) (KB|MB|GB)", sys.argv[2]); total = int(re.search(r"total (\d+)", open(sys.argv[3]).read())[1])
    if not m: sys.exit("no size in: " + sys.argv[2])
    said = float(m[1].replace(",", "")) * {"KB": 1e3, "MB": 1e6, "GB": 1e9}[m[2]]
    print("said %d, there %d" % (said, total)); sys.exit(0 if abs(said - total) <= max(300000, total * 0.02) else 1)
