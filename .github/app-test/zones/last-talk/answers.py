# Temporary: long answers of the made-up service, cut into the pieces they arrive in, and the cover of the made-up song.
import re, struct, zlib
def code(n):
    out = ["Here is the **whole** ", "program. See [the guide](https://example.com/guide).\n\n", "```swift\n"]
    for i in range(1, n + 1):
        if i % 12 == 0: out.append("\n")
        else: out += ["    let value%d = " % i, "compute(%d, with: " % i, "\"text\") // *line* %d\n" % i]
    return out + ["```\n\n", "That is **all** of it. ", "THEEND%d" % n]
def answer(word):
    """The pieces and the seconds between two of them, or None."""
    m = re.fullmatch(r"(lines|plain|slow)(\d+)", word)
    if m and m[1] == "lines": return code(int(m[2])), .01
    if m and m[1] == "plain": return ["This is line %d of it.\n" % i for i in range(1, int(m[2]) + 1)] + ["THEEND%s" % m[2]], 1 / 80
    if m and m[1] == "slow": return code(int(m[2])), .04
    if word == "links": return ["Two links.\n\n", "[OPENFILE](file:///System/Applications/Calculator.app)\n\n", "[OPENPAGE](http://localhost:8099/hit?p=link&x=page)\n\n"] + ["dot "] * 60, .2
    return None
def picture():
    side = 300; rows = b"".join(b"\0" + b"".join(bytes((230 - x // 3, 40 + y // 3, 60 + (x + y) // 4)) if (x // 50 + y // 50) % 2 else bytes((250, 170 - y // 3, 40)) for x in range(side)) for y in range(side))
    part = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(rows)) + part(b"IEND", b"")
