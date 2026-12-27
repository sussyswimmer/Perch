# main.py PART:TRIES …: runs the parts one after the other. One that breaks does not take the others along.
import sys, time, traceback
import pt, displays, rest
want = 0; pt.looks()
for a in sys.argv[1:]:
    name, n = a.split(":"); want += int(n); had = len(pt.RES)
    if time.time() > pt.DEADLINE - 25: print("NOTE no time left for", name); continue
    m, f = name.split(".")
    try: getattr({"d": displays, "r": rest}[m], f)()
    except Exception: traceback.print_exc(file=sys.stdout); pt.shot("broke-" + f)
    try: displays.unplugged(); m == "d" and pt.puppet("mode", 1920, 1080)
    except Exception: pass
    if len(pt.RES) - had != int(n): print("NOTE %s: %d tries, %s were meant" % (name, len(pt.RES) - had, n))
    if not pt.FAKE: print("   Perch %s, %d s left" % (pt.pids(), pt.DEADLINE - time.time()))
sys.exit(pt.summary(want))
