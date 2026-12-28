# Temporary: run 1, measures. Every part on its own, so one that breaks does not take the others along.
import sys, time, traceback
import pt, bench, drags
def part(f, *a):
    try: return f(*a)
    except Exception: traceback.print_exc(file=sys.stdout); pt.shot("broke-" + f.__name__); return None
part(drags.prepare); part(bench.bench); print("   %d s left" % drags.left())
part(pt.lay, drags.the()); pt.tell("Finder", "close every window", "activate"); pt.idle(); pt.shot("dock"); part(drags.dates)
r = part(drags.carries, (0, 1, 2, 3, 4)); good, spare = r if r else ({}, ["Elm", "Fir"]); print("   %d s left" % drags.left())
best = max((2, 1, 4, 3), key=lambda w: (good.get(w) or []).count("PASS")); print("\n   THE BEST WAY: %d %s" % (best, drags.WAYS[best]))
part(drags.consequences, 0, 6, spare[:1]); part(drags.lasting); print("   %d s left" % drags.left()); drags.way(0); pt.quit(); pt.start(); part(drags.lasting)
def rows():
    class C:
        def there(s, ok, w): print("   there:" if ok else "   NOT there:", w)
    drags.closed_(); pt.click(pt.tile(drags.SHELF)); pt.nap(1); pt.shot("shelf-rows"); drags.closed_(); drags.notch(C(), "Shelf", "x"); pt.shot("notch-rows"); pt.idle()
part(rows)
if drags.enough(330 if drags.V26 else 60, "the best way on the other targets"): part(pt.lay, drags.the()); pt.idle(); part(drags.consequences, best, 20, spare[1:2])
if drags.V26: part(drags.firsts, 10)
print("\n   FINDER:", {"%s, %s%s" % (drags.WAYS[k[0]], k[1], ", Option" if k[2] else ""): v for k, v in drags.WHAT.items()})
sys.exit(pt.summary(len(pt.RES)))
