# Temporary: sides.py A B x0 y0 x1 y1 : whether the same lines stand at the same places in two pictures of the launcher.
# Strip by strip of ten points, each may lie up to four points higher or lower. Prints how many of the light points differ in the worst strip but one, in percent,
# and where the lines begin and end in both.
import struct, sys, zlib
def grey(path):
    """The brightness of every point of a PNG, one row after the other."""
    d = open(path, "rb").read(); at, z, wide, high, kind, bits = 8, b"", 0, 0, 0, 0
    while at < len(d):
        n, name = struct.unpack(">I4s", d[at:at + 8]); body = d[at + 8:at + 8 + n]; at += 12 + n
        if name == b"IHDR": wide, high, bits, kind = struct.unpack(">IIBB", body[:10])
        elif name == b"IDAT": z += body
    each = {0: 1, 2: 3, 4: 2, 6: 4}[kind] * bits // 8; raw = zlib.decompress(z); row = wide * each; before = bytearray(row); rows = []
    for y in range(high):
        f, line = raw[y * (row + 1)], bytearray(raw[y * (row + 1) + 1:(y + 1) * (row + 1)])
        for i in range(row):
            a = line[i - each] if i >= each else 0; b = before[i]
            if f == 0: break
            if f == 1: line[i] = (line[i] + a) & 255
            elif f == 2: line[i] = (line[i] + b) & 255
            elif f == 3: line[i] = (line[i] + (a + b) // 2) & 255
            else:
                c = before[i - each] if i >= each else 0; p = a + b - c; q = min((abs(p - a), 0, a), (abs(p - b), 1, b), (abs(p - c), 2, c))[2]; line[i] = (line[i] + q) & 255
        rows.append(bytes(line[bits // 8 * (1 if kind in (2, 6) else 0)::each])); before = line   # green, or the one there is
    return rows
def edges(rows, x0, y0, x1, y1):
    """The left and right end of every line of text."""
    out, now = [], None
    for y in range(y0, y1 + 1):
        ink = [x for x in range(x0, x1) if rows[y][x] > 120] if y < y1 else []
        if ink: now = [min(now[0], ink[0]), max(now[1], ink[-1]), now[2], y] if now else [ink[0], ink[-1], y, y]
        elif now: out.append(now); now = None
    return out
def same(a, b, x0, y0, x1, y1, step=10, play=4):
    shares, moved, seen = [0, 0], set(), 0
    for y in range(y0 + play, y1 - step - play + 1, step):
        best = None
        for dy in sorted(range(-play, play + 1), key=abs):
            ink = off = 0
            for k in range(y, y + step):
                p, q = a[k], b[k + dy]
                for x in range(x0, x1):
                    if p[x] > 90 or q[x] > 90:
                        ink += 1; off += abs(p[x] - q[x]) > 60
            share = off * 100 / ink if ink > 20 else 0
            if best is None or share < best[0]: best = (share, dy, ink)
        if best[2] > 20: seen += 1; moved.add(best[1]); shares.append(best[0])
    return sorted(shares)[-2], sorted(moved), seen   # the worst but one: the strip over a seam holds two lines that lie three points further apart
if __name__ == "__main__":
    a, b = grey(sys.argv[1]), grey(sys.argv[2]); box = list(map(int, sys.argv[3:7])); w, m, n = same(a, b, *box)
    print("%d %d %s" % (round(w), n, ",".join(map(str, m))))
    for name, r in (("first", a), ("second", b)): print("  %s: %s" % (name, " ".join("%d-%d" % (e[0], e[1]) for e in edges(r, *box))))
