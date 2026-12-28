# Temporary: judge.py : what became of the typed words, in one line for each kind of round
import glob, json, os, statistics
OUT = os.environ["OUT"]
for f in sorted(glob.glob(OUT + "/words-*.txt")):
    d = [json.loads(l) for l in open(f) if l.strip()]; good = [x for x in d if "void" not in x]; w = [x.get("whole") for x in good]; k = [x for x in w if x is not None]
    if not good: print("WORDS VOID %s: %d typed, none could be read" % (os.path.basename(f), len(d))); continue
    s = sorted(k); q = lambda p: s[min(len(s) - 1, int(len(s) * p))] if s else 0
    print("WORDS %-16s typed %3d, void %2d | late (over 0.32 s) %3d, over 0.5 s %3d, over 1 s %3d, never whole %d | middle %.3f, nine of ten within %.3f, latest %.3f | late (word:seconds@age of Perch): %s" % (
        os.path.basename(f)[6:-4], len(good), len(d) - len(good), sum(x > 0.32 for x in k), sum(x > 0.5 for x in k), sum(x > 1 for x in k), len(w) - len(k), q(0.5), q(0.9), s[-1] if s else 0,
        " ".join("%s:%.2f@%s" % (x["word"], x["whole"], x.get("age", "?")) for x in good if x.get("whole") and x["whole"] > 0.32)[:700]))
    for x in d:
        if "void" in x: print("   VOID", x["word"], x["void"])
        elif x.get("whole") is None: print("   NEVER %s: at the end “%s”; macOS handed on “%s”, behind the programs that take keys “%s”" % (x["word"], x.get("at5"), x.get("s1"), x.get("s2")))
