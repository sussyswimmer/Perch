# Temporary: reads what sessions.sh kept of the window switcher. `cards.py list` holds what --switcher-list prints against
# the windows of macOS. `cards.py NAME` reads what `look NAME` kept while Command was down: the windows, the tree for
# Accessibility and the picture of the screen. It answers with four words: the number of the marked card, whether the cards
# are the windows of macOS from front to back, what the cards say, and whether they show the windows. The mark and the
# pictures are taken from the picture of the screen, as that is what a person sees.
import re, struct, sys

ROW = re.compile(r'^(.*?) #(\d+) "(.*)" layer (-?\d+) alpha ([\d.e-]+) \[(-?\d+),(-?\d+) (\d+)x(\d+)\]$')
PART = re.compile(r'^ +(AX\w+)\S*(?: desc=| )"([^"]*)".* \[(-?\d+),(-?\d+) (\d+)x(\d+)\](?: \{.*\})?$')
LABEL, GAP, PAD = 26, 14, 22


def lines(path):
    return open(path, encoding="utf-8", errors="replace").read().split("\n")


def told(text):
    print(text, file=sys.stderr)


def windows(path):
    """The rows of `puppet windows`, front to back: app, number, title, layer, left, top, width, height."""
    found = [m.groups() for m in map(ROW.match, lines(path)) if m and float(m.group(5)) > 0.01]
    return [(a, int(n), t, int(l), int(x), int(y), int(w), int(h)) for a, n, t, l, _, x, y, w, h in found]


def listed(all_rows):
    """Those the switcher takes: the ordinary layer, and not too small."""
    return [r for r in all_rows if r[3] == 0 and r[6] >= 120 and r[7] >= 80]


def compare_list():
    real = [f"w{n} {a} at {x},{y} {w}x{h} title {len(t)} chars, on this Space" for a, n, t, _, x, y, w, h in listed(windows("out/list.win"))]
    said = [re.sub(r" pid \d+ ", " ", l) for l in lines("out/switcher-list.txt") if re.match(r"w\d+ ", l)]
    for i in range(max(len(real), len(said))):
        a, b = (x[i] if i < len(x) else "nothing" for x in (real, said))
        told(f"{i + 1}: {a}" if a == b else f"{i + 1}: macOS has {a}, the list has {b}")
    sys.exit(0 if real and real == said else 1)


class Picture:
    def __init__(self, path, points):
        self.data = open(path, "rb").read()
        self.start, = struct.unpack_from("<I", self.data, 10)
        self.wide, high, _, self.bits = struct.unpack_from("<iiHH", self.data, 18)
        self.high, self.upright = abs(high), high < 0
        self.scale = self.wide / points

    def light(self, x, y):
        """How light the darkest of the three colors is at a point of the screen, from 0 to 1."""
        x, y = int(x * self.scale), int(y * self.scale)
        if not (0 <= x < self.wide and 0 <= y < self.high):
            return 0.0
        row = y if self.upright else self.high - 1 - y
        at = self.start + row * ((self.wide * self.bits + 31) // 32 * 4) + x * (self.bits // 8)
        return min(self.data[at:at + 3]) / 255


def planned(wins, panel):
    """Where the cards have to be, when the tree has none: one row of large cards."""
    wide = [width(w, 176) for w in wins]
    x = panel[4] + (panel[6] - sum(wide) - GAP * (len(wide) - 1)) / 2
    out = []
    for w, one in zip(wins, wide):
        out.append(("", x, panel[5] + PAD, one, 176 + LABEL))
        x += one + GAP
    return out


def width(win, high):
    return round(min(max(high * win[6] / win[7], high * 0.8), high * 1.9))


def cards_of(name, panel):
    """The cards in the tree of the panel: name, left, top, width, height."""
    out, inside = [], False
    place = f"[{panel[4]},{panel[5]} {panel[6]}x{panel[7]}]"
    for l in lines(f"out/{name}.tree"):
        if l[:1] not in ("", " "):
            inside = place in l
        m = PART.match(l) if inside else None
        if m and m.group(1) not in ("AXStaticText", "AXImage") and 90 < int(m.group(6)) < panel[7] - 30:
            out.append((m.group(2), *(int(m.group(i)) for i in range(3, 7))))
    return out


def main(name):
    rows = windows(f"out/{name}.win")
    wins = listed(rows)
    panel = next((r for r in rows if r[0] == "Perch" and r[3] == 101), None)
    order = ", ".join(f'{w[0]} "{w[2]}"' for w in wins)
    if panel is None:
        told(f"{name}: the list is not open; macOS has {order}")
        return print("none closed none none")
    cards = cards_of(name, panel)
    there = bool(cards)
    if not there:
        told(f"{name}: no card in the tree for Accessibility")
        cards = planned(wins, panel)
    picture = Picture(f"out/{name}.bmp", max((r[6] for r in rows if r[4] == 0 and r[5] == 0), default=1920))
    # The marked card has a white edge eight points around it. A neighbor has one of its sides close by, never both.
    edge = [min(max(picture.light(x + w / 2, y - d) for d in (5, 6, 7, 8)), max(picture.light(x + w / 2, y + h + d) for d in (5, 6, 7, 8))) for _, x, y, w, h in cards]
    marked = [i + 1 for i, e in enumerate(edge) if e > 0.6]
    same = there and len(cards) >= len(wins) and all(c[0].startswith(w[0]) and abs(c[3] - width(w, c[4] - LABEL)) <= 2 for c, w in zip(cards, wins))
    pairs = list(zip(cards, wins))
    words = "named" if there and all(c[0] == f"{w[0]}, {w[2]}" for c, w in pairs) else "apps" if there and all(c[0] == w[0] for c, w in pairs) else "other"
    # A page of TextEdit is white where a card without a picture is dark, beside the icon in the middle.
    pages = [picture.light(c[1] + c[3] * 0.15, c[2] + (c[4] - LABEL) * 0.6) > 0.6 for c, w in pairs if w[0] == "TextEdit"]
    shown = "pictured" if pages and all(pages) else "some" if any(pages) else "icons"
    told(f"{name}: cards " + " | ".join(("[%s]" if i + 1 in marked else "%s") % (c[0] or "?") + f" {c[3]:g} wide, edge {edge[i]:.2f}" for i, c in enumerate(cards)))
    told(f"{name}: macOS has {order}")
    print(marked[0] if len(marked) == 1 else 0, "same" if same else "other" if there else "unknown", words, shown)


compare_list() if sys.argv[1] == "list" else main(sys.argv[1])
