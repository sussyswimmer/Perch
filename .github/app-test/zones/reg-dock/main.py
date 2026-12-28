# main.py PART:CASES …: runs the parts one after the other. One that breaks does not take the others along.
import sys, time, traceback
import pt, world, dock, panel
want, left = 0, []; pt.looks()
for a in sys.argv[1:]:
    name, n = a.split(":"); want += int(n); had = len(pt.RES); t = time.monotonic()
    if t > pt.DEADLINE - 25: left.append(name); print("NOTE NOT REACHED, no time left:", name); continue
    try: getattr(dock if hasattr(dock, name) and name in ("first", "stand", "hide", "second", "folders", "soon", "calendar", "tiles") else panel, name)()
    except Exception: traceback.print_exc(file=sys.stdout); pt.shot("broke-" + name)
    try: world.unplugged(); pt.puppet("key", "esc")
    except Exception: pass
    if len(pt.RES) - had != int(n): print("NOTE %s: %d tries, %s were meant" % (name, len(pt.RES) - had, n))
    print("   %s took %d s, Perch %s, %d s left" % (name, time.monotonic() - t, pt.pids(), pt.DEADLINE - time.monotonic()))
print("NOTE not reached:", ", ".join(left) or "nothing, every part ran"); sys.exit(pt.summary(want))
