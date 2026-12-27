# fit ACTION "area" GAP "frame" WxH : is the window with that smallest size where it should be? prints what was wanted, 0 when so
# glide "area" < samples : the last step of a glide, and how far out of the area the window was seen
import math, sys
def rect(s): return tuple(map(float, s.split()))
t = 1 / 3
U = dict(maximize=(0,0,1,1), left=(0,0,.5,1), right=(.5,0,1,1), top=(0,0,1,.5), bottom=(0,.5,1,1), topLeft=(0,0,.5,.5), topRight=(.5,0,1,.5), bottomLeft=(0,.5,.5,1), bottomRight=(.5,.5,1,1), firstThird=(0,0,t,1), centerThird=(t,0,2*t,1), lastThird=(2*t,0,1,1))
r = lambda v: math.floor(v + .5)
if sys.argv[1] == "fit":
    a = sys.argv[2]; X, Y, W, H = rect(sys.argv[3]); g = float(sys.argv[4])
    try: f = rect(sys.argv[5])
    except ValueError: sys.exit("no window")
    m = list(map(float, sys.argv[6].split("x"))); u = U[a]; X += g; Y += g; W -= 2 * g; H -= 2 * g
    def side(o, l, a0, a1, least):
        s = o + a0 * l + (g / 2 if a0 > 0 else 0); e = o + a1 * l - (g / 2 if a1 < 1 else 0); n = max(e - s, least)
        if a0 == 0: return s, n
        if a1 == 1: return e - n, n
        return max(o, min((s + e) / 2 - n / 2, o + l - n)), n
    x, w = side(X, W, u[0], u[2], m[0]); y, h = side(Y, H, u[1], u[3], m[1])
    print("wanted %d %d %d %d, is %d %d %d %d" % (r(x), r(y), r(w), r(h), *f)); sys.exit(0 if all(abs(p - q) <= 2 for p, q in zip((x, y, w, h), f)) else 1)
X_, Y_, W_, H_ = rect(sys.argv[2]); s = [list(map(float, l.split())) for l in sys.stdin if len(l.split()) == 5]
if len(s) < 2: sys.exit("no movement seen")
out = max(max(f[1] + f[3] - X_ - W_, X_ - f[1], f[2] + f[4] - Y_ - H_, Y_ - f[2]) for f in s)
last = max(abs(p - q) for p, q in zip(s[-1][1:], s[-2][1:])); big = max(max(abs(p - q) for p, q in zip(b[1:], a[1:])) for a, b in zip(s, s[1:]))
print("%d places in %.2f s, last step %d, largest step %d, furthest out %d, end %s" % (len(s), s[-1][0] - s[0][0], last, big, out, s[-1][1:])); sys.exit(0 if last <= 40 and out <= 2 else 1)
