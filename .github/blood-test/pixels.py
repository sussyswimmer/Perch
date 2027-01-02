# Temporary: what capture.sh reads from pictures, without a library. Places are in points of the picture, K pixels each.
#   pixels.py veil PLAIN DARK CHOSEN K X Y W H   a page before, under the dark, and as the chosen window
#   pixels.py same ONE TWO K X Y W H             this part is the same in both
#   pixels.py marks PICTURE K X Y                the arrow and the words that capture.sh draws; X Y is where the marked picture begins
#   pixels.py arrow PICTURE K X Y                the same, and only the arrow has to be there
#   pixels.py rows PICTURE K TEXT ANSWERS FAR TOP END   the lines of a sheet between TEXT and ANSWERS, and its answers up to FAR
#   pixels.py lit PICTURE K X Y...               which of the rows at Y... have a ground at X
#   pixels.py width PICTURE POINTS               how wide the icon is in the middle of a picture so many points wide
#   pixels.py rules PICTURE K X TOP END          the lines of half a point that cross X between TOP and END, one at least
import struct, sys, zlib


class Picture:
    """A png of 8 or 16 bits, read row by row as far down as it is asked for."""

    def __init__(self, path, k):
        b = open(path, "rb").read()
        self.k, self.rows, at, data = float(k), [], 8, b""
        while at < len(b):
            size, kind = struct.unpack_from(">I4s", b, at)
            if kind == b"IHDR": self.wide, self.high, deep, color = struct.unpack_from(">IIBB", b, at + 8)
            if kind == b"IDAT": data += b[at + 8:at + 8 + size]
            at += size + 12
        self.data, self.byte = zlib.decompress(data), deep // 8
        self.step = {0: 1, 2: 3, 4: 2, 6: 4}[color] * self.byte
        self.grey = color in (0, 4)

    def row(self, y):
        n, s = self.wide * self.step, self.step
        while len(self.rows) <= y:
            at = len(self.rows) * (n + 1)
            how, r, up = self.data[at], bytearray(self.data[at + 1:at + 1 + n]), self.rows[-1] if self.rows else bytearray(n)
            if how == 1:
                for i in range(s, n): r[i] = (r[i] + r[i - s]) & 255
            elif how == 2: r = bytearray((a + c) & 255 for a, c in zip(r, up))
            elif how == 3:
                for i in range(n): r[i] = (r[i] + (((r[i - s] if i >= s else 0) + up[i]) >> 1)) & 255
            elif how == 4:
                for i in range(n):
                    a, c, d = (r[i - s], up[i], up[i - s]) if i >= s else (0, up[i], 0)
                    p, q, t = abs(c - d), abs(a - d), abs(a + c - 2 * d)
                    r[i] = (r[i] + (a if p <= q and p <= t else c if q <= t else d)) & 255
            self.rows.append(r)
        return self.rows[y]

    def dot(self, x, y):
        """Red, green and blue of one pixel. Outside there is black."""
        if not (0 <= x < self.wide and 0 <= y < self.high): return (0, 0, 0)
        r, i = self.row(y), x * self.step
        return (r[i],) * 3 if self.grey else (r[i], r[i + self.byte], r[i + 2 * self.byte])

    def span(self, a, b): return range(round(a * self.k), round(b * self.k))
    def light(self, x, y): return sum(self.dot(round(x * self.k), round(y * self.k))) / 3


def veil(plain, dark, chosen, k, x, y, w, h):
    # The same two pixels in all three: the whitest and the blackest of the page. The Swift app lays black at 0.26 over
    # the screen, and white at 0.1 over the chosen window.
    all3 = [Picture(p, k) for p in (plain, dark, chosen)]
    spots = [(sum(all3[0].dot(i, j)), i, j) for j in all3[0].span(y, y + h) for i in all3[0].span(x, x + w)]
    (_, a, b), (_, c, d) = max(spots), min(spots)
    page, words = [sum(p.dot(a, b)) / 3 for p in all3], [sum(p.dot(c, d)) / 3 for p in all3]
    want, want2 = page[0] * 0.74, 25.5 + words[0] * 0.9
    print(f"the page: {page[0]:.0f}, under the dark {page[1]:.0f} (right: {want:.0f}); the words: {words[0]:.0f}, in the chosen window {words[2]:.0f} (right: {want2:.0f})")
    return page[0] - words[0] > 120 and abs(page[1] - want) <= 8 and abs(words[2] - want2) <= 12


def same(one, two, k, x, y, w, h):
    a, b = Picture(one, k), Picture(two, k)
    spots = [(i, j) for j in a.span(y, y + h) for i in a.span(x, x + w)]
    other = sum(max(abs(c - d) for c, d in zip(a.dot(i, j), b.dot(i, j))) > 6 for i, j in spots)
    print(f"{other} of {len(spots)} points are not the same")
    return other * 100 < len(spots)


def marks(picture, k, x, y):
    p = Picture(picture, k)
    red = lambda i, j: (lambda c: c[0] > 150 and c[0] > 2 * c[1] and c[0] > 2 * c[2])(p.dot(i, j))
    near = max(1, round(3 * p.k))
    # The arrow goes from 50 50 to 170 170. Its line is there all the way, and what lies beside it stays as it was.
    way = [50 + 120 * (0.05 + 0.75 * n / 20) for n in range(21)]
    hit = lambda a, b: any(red(round((x + a) * p.k) + i, round((y + b) * p.k) + j) for i in range(-near, near + 1) for j in range(-near, near + 1))
    on, off = sum(hit(t, t) for t in way), sum(hit(t + 25, t - 25) for t in way)
    words = sum(red(i, j) for j in p.span(y + 94, y + 122) for i in p.span(x + 188, x + 262))
    print(f"{p.wide}x{p.high}: the arrow's line is red at {on} of 21 places, beside it {off}; the words have {words} red points")
    return on >= 19 and off == 0, words >= 15 * p.k * p.k


def bands(p, left, right, top, end):
    """The middles of the rows in which something light stands."""
    out, first = [], None
    for y in p.span(top, end):
        some = any(max(p.dot(x, y)) > 110 for x in p.span(left, right))
        if some and first is None: first = y
        if not some and first is not None: out.append((first + y) / 2 / p.k); first = None
    return out


def rules(p, x, top, end):
    """Where a line no thicker than a point crosses X: lighter than what lies over and under it, which are alike."""
    at, out, rows = round(x * p.k), [], p.span(top, end)
    light = {y: sum(p.dot(at, y)) / 3 for y in range(rows[0] - 1, rows[-1] + round(p.k) + 2)}
    for y in rows:
        for thick in range(1, round(p.k) + 1):
            over, under = light[y - 1], light[y + thick]
            if abs(over - under) < 3 and all(light[y + i] > over + 8 for i in range(thick)): out.append(y / p.k)
    return out


def width(picture, points):
    """From the first to the last point of the middle row that is not as the bar at that end."""
    p = Picture(picture, 1)
    row = [p.dot(x, p.high // 2) for x in range(p.wide)]
    far = lambda a, b: max(abs(c - d) for c, d in zip(a, b)) > 12
    left = next((i for i, c in enumerate(row) if far(c, row[0])), None)
    right = next((i for i, c in enumerate(reversed(row)) if far(c, row[-1])), None)
    return 0 if left is None or right is None else (p.wide - left - right) * points / p.wide


def glow(picture):
    """The light of everything in the picture, from its top to its bottom, in steps of 255, as a column of pixels
    has it on average. A line of one pixel gives its own strength, wherever between two pixels it lies."""
    p = Picture(picture, 1)
    return sum(sum(p.dot(x, y)) / 3 for x in range(p.wide) for y in range(p.high)) / p.wide


def shades(picture):
    """How many grays there are. What nothing was drawn on has one or two."""
    p = Picture(picture, 1)
    return len({sum(p.dot(x, y)) // 3 for x in range(p.wide) for y in range(p.high)})


def main(what, a):
    n = [float(x) for x in a[{"veil": 3, "same": 2}.get(what, 1):]]
    if what == "width":
        wide = width(a[0], *n); print(f"{wide:.1f}"); return wide > 0
    if what == "glow":
        light = glow(a[0]); print(f"{light:.0f}"); return light > 0
    if what == "shades":
        many = shades(a[0]); print(f"{many} grays"); return many >= 30
    if what == "veil": return veil(*a[:3], *n)
    if what == "same": return same(*a[:2], *n)
    if what in ("marks", "arrow"):
        arrow, words = marks(a[0], *n)
        return arrow and (words or what == "arrow")
    p = Picture(a[0], n[0])
    if what == "rows":
        text, answers, far, top, end = n[1:]
        lines, beside = bands(p, text, answers - 8, top, end), bands(p, answers + 8, far - 8, top, end)
        print("lines at", *(f"{y:.0f}" for y in lines)); print("answers at", *(f"{y:.0f}" for y in beside))
        return len(lines) > 0 and len(lines) == len(beside) and all(abs(a - b) <= 5 for a, b in zip(lines, beside))
    if what == "rules":
        found = rules(p, *n[1:])
        print("rules at", *(f"{y:.1f}" for y in found)); return len(found) > 0
    x, rows = n[1], n[2:]
    bare = p.light(x, rows[-1] + 60)
    print(*([str(i + 1) for i, y in enumerate(rows) if p.light(x, y) > bare + 6] or ["none"]))
    return True


sys.exit(0 if main(sys.argv[1], sys.argv[2:]) else 1)
