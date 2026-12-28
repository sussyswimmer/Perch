# Temporary: long answers of the made-up service, cut into the pieces they arrive in, and the cover of the made-up song.
import re, struct, zlib
def code(n):
    out = ["Here is the **whole** ", "program. See [the guide](https://example.com/guide).\n\n", "```swift\n"]
    for i in range(1, n + 1):
        if i % 12 == 0: out.append("\n")
        else: out += ["    let value%d = " % i, "compute(%d, with: " % i, "\"text\") // *line* %d\n" % i]
    return out + ["```\n\n", "That is **all** of it. ", "THEEND%d" % n]
def cut(text, n): return [text[i:i + n] for i in range(0, len(text), n)]
NESTED = "Write it **so**:\n\n````markdown\n# A page\n```python\nprint(\"hi\")\n```\nand on\n````\n\nA table:\n\n| name | size |\n|---|---|\n| one | 10 |\n\nThat is **all** of it. THEEND4"
ASIAN = "".join("第%d行：这是**一段**中文，后面是日本語の文章です。「はい、そうです」と言いました。한국어도 있습니다。\n" % i + ("\n```swift\nlet 名字%d = \"小明\" // 名字\nlet 値 = 10\n```\n\n" % i if i % 9 == 0 else "") for i in range(1, 91)) + "就这些。THEEND777"
HALF = code(40)[:-3] + ["    let last = 1\n"]
OPEN = ["Here is the start:\n\n```swift\n", "let a = 1\n", "let b = 2\n", "let na"]
# how it ends: the last event, and the seconds before it; and the seconds before the first word
ENDS = {"half": ("error", .8), "halfnow": ("error", 0), "open": ("max_tokens", 0)}
BEFORE = {"late": 5}
def answer(word):
    """The pieces and the seconds between two of them, or None."""
    m = re.fullmatch(r"(lines|plain|slow)(\d+)", word)
    if m and m[1] == "lines": return code(int(m[2])), .01
    if m and m[1] == "plain": return ["This is line %d of it.\n" % i for i in range(1, int(m[2]) + 1)] + ["THEEND%s" % m[2]], 1 / 80
    if m and m[1] == "slow": return code(int(m[2])), .04
    if word == "nested": return cut(NESTED, 3), .02
    if word == "asian": return cut(ASIAN, 2), .004
    if word in ("half", "halfnow"): return HALF, .02
    if word == "open": return OPEN, .1
    if word == "late": return ["These ", "are ", "the late words."], .2
    if word == "links": return ["Two links.\n\n", "[OPENFILE](file:///System/Applications/Calculator.app)\n\n", "[OPENPAGE](http://localhost:8099/hit?p=link&x=page)\n\n"] + ["dot "] * 60, .2
    return None
def picture():
    side = 300; rows = b"".join(b"\0" + b"".join(bytes((230 - x // 3, 40 + y // 3, 60 + (x + y) // 4)) if (x // 50 + y // 50) % 2 else bytes((250, 170 - y // 3, 40)) for x in range(side)) for y in range(side))
    part = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(rows)) + part(b"IEND", b"")
