# main.py PART …: runs the parts one after the other. One that breaks does not take the others along.
import sys, time, traceback
import pt, groups, layouts, places
try: import screens_
except ImportError: screens_ = None
parts = {f: getattr(m, f) for m in (groups, layouts, places, screens_) if m for f in dir(m) if callable(getattr(m, f)) and getattr(getattr(m, f), "__module__", "") == m.__name__}
want = 0; pt.looks()
for a in sys.argv[1:]:
    name, n = a.split(":"); want += int(n); had = len(pt.RES)
    if time.time() > pt.DEADLINE - 25: print("NOTE no time left for", name); continue
    try: parts[name]()
    except Exception: traceback.print_exc(file=sys.stdout); pt.shot("broke-" + name)
    if len(pt.RES) - had != int(n): print("NOTE %s: %d tries, %s were meant" % (name, len(pt.RES) - had, n))
    if not pt.FAKE: print("   Perch %s, %d s left" % (pt.pids(), pt.DEADLINE - time.time()))
sys.exit(pt.summary(want))
