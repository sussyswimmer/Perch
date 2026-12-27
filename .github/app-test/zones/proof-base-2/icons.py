# Icons through `Perch --mcp`: whole pictures are taken, half ones are not, and the icon from before stays.
import os, struct, sys, zlib, hashlib, time
sys.argv = ["mcp", "none"]; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import mcp
W = mcp.W
def apng(path, frames=12, side=256, cut=None):
    def chunk(k, d): return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    b = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 6, 0, 0, 0)) + chunk(b"acTL", struct.pack(">II", frames, 0)); n = 0
    for f in range(frames):
        rows = b"".join(b"\0" + b"".join(bytes([(x + f * 20) % 256, (y * 2) % 256, 120, 255]) for x in range(side)) for y in range(side))
        b += chunk(b"fcTL", struct.pack(">IIIIIHHBB", n, side, side, 0, 0, 1, 12, 0, 0)); n += 1
        d = zlib.compress(rows)
        if f == 0: b += chunk(b"IDAT", d)
        else: b += chunk(b"fdAT", struct.pack(">I", n) + d); n += 1
    b += chunk(b"IEND", b"")
    open(path, "wb").write(b[:int(len(b) * cut)] if cut else b); return path
good, half = mcp.png(W + "/good.png", 512, 512), mcp.png(W + "/half.png", 512, 512, noise=True, cut=0.5)
film, halffilm = apng(W + "/film.png"), apng(W + "/halffilm.png", cut=0.5)
s = mcp.S(); s.ask("initialize", mcp.INIT)
def icon():
    s.tool("get_app_icon", {"app": "Notes"}); return hashlib.sha1(s.pic or b"").hexdigest()[:10]
def step(label, file, taken):
    was = icon(); r = s.tool("set_app_icon", {"app": "Notes", "file": file}); time.sleep(0.5); now = icon()
    ok = (now != was and not r.startswith("isError")) if taken else (now == was and "not whole" in r)
    print(("PASS " if ok else "FAIL ") + label + ": " + r + "  icon " + was + " -> " + now)
step("a whole PNG", good, True); step("half a PNG", half, False); step("an animated PNG", film, True); step("half an animated PNG", halffilm, False)
print("  " + s.tool("reset_app_icon", {"app": "Notes"})); s.p.kill()
