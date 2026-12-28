# Temporary: a made-up Mac, so the judge of this zone can be tried on Linux. FAKE says how Perch and Finder behave:
# good; dead: nothing comes back; wrong: the oldest one comes back; twice: two windows come back; other: another folder comes back;
# stuck: windows do not close; disk: a folder of the next disk comes back; wakes: Finder comes back after it was quit; stays: Finder does not quit; quiet: it says nothing when there is nothing; loose: windows in the Dock and other tabs count as closed.
import os, sys
class Fake:
    fake = True; mode = os.environ["FAKE"]; H = os.path.realpath(os.path.expanduser("~")) + "/ReopenTest"
    def __init__(self): self.w, self.n, self.closed, self.run, self.opt, self.said, self.f, self.pid, self.ok, self.moved = [], 10, [], False, False, [], "Finder", 1, True, {}; self.vols, self.away = set(), 0; self.run = self.opt = bool(os.environ.get("KEEP"))
    def nap(self, s): self.said = [] if s > 2 else self.said
    def windows(self): return [dict(id=str(w["id"]), path=w["path"] or "?", name=w["name"], dock=w["dock"]) for w in self.w]
    def new(self, path, name=None, at=(0, 0), tab=0):
        self.n += 1; self.w.insert(0, dict(id=self.n, path=path, name=name or os.path.basename(path), dock=False, at=at, back=path, tab=tab or self.n, own=not path)); self.f = "Finder"
    def open(self, path, x=300, y=120): self.new(path, at=(x, y))
    def go(self, path): self.w[0].update(path=path, name=os.path.basename(path), back=path)
    def gone(self, w):
        self.w.remove(w)
        if self.run and self.opt and (w["back"] or w["own"] and not w["path"]): self.closed.append((w["back"], w["name"]))
    def shut(self, path): [self.gone(w) for w in list(self.w) if w["path"] == path]
    def closeall(self):
        for w in list(self.w): self.gone(w)
    def key(self, *ks):
        for k in ks:
            top = self.w[0] if self.w else None
            if k == "cmd+w" and top and self.mode != "stuck": self.gone(top)
            elif k == "cmd+opt+w": self.closeall()
            elif k == "cmd+shift+w" and top: [self.gone(w) for w in list(self.w) if w["tab"] == top["tab"]]
            elif k == "cmd+t": self.new("", "Recents", tab=top["tab"]); self.w[0]["own"] = True
            elif k == "cmd+shift+f":
                if top: top.update(path="", name="Recents", back="", own=True)
                else: self.new("", "Recents")
            elif k in ("cmd+shift+r", "cmd+shift+i", "cmd+shift+c", "cmd+shift+k"): self.new("", k)
            elif k == "cmd+f": top.update(path="", name="Searching")
            elif k == "ctrl+shift+tab": self.w[0], self.w[1] = self.w[1], self.w[0]; self.loose(self.w[1])
            elif k == "cmd+m": top["dock"] = True; self.w = self.w[1:] + self.w[:1]; self.loose(top)
            elif k == "cmd+shift+t" and self.run and self.opt and self.mode != "dead": self.back()
            elif k == "cmd+shift+t" and self.run and self.opt: self.said = ["No closed window to reopen"]
    def loose(self, w):
        if self.mode == "loose": self.closed.append((w["path"], w["name"]))
    def back(self):
        if not self.ok: self.said = ["Could not ask Finder", "Allow Automation in System Settings"]; return
        while self.closed:
            p, n = self.closed.pop(0 if self.mode == "wrong" else -1); p = p if not p or self.isdir(p) else self.moved.get(p, p)
            if p and (not self.isdir(p) or "/.Trash" in p): continue
            if self.mode == "other": p, n = self.H, None
            self.new(p, n if not p else None)
            if self.mode == "twice": self.new(p, n if not p else None)
            return
        if self.mode != "quiet": self.said = ["No closed window to reopen"]
    def type(self, s): pass
    def isdir(self, p): return p in self.vols if p.startswith("/Volumes/") else os.path.isdir(p)
    def quitfinder(self):
        if self.mode != "stays": self.away, self.f = self.pid, "Perch"; self.w = []
    def launch(self): self.pid = self.away + 1 if self.away else self.pid; self.away, self.f = 0, "Finder"
    def titles(self): return [w["name"] for w in self.w]
    def image(self, name): pass
    def attach(self, name): self.vols.add("/Volumes/" + name); return 5, 2, 100 + ("B" in name)
    def eject(self, name):
        self.vols.discard("/Volumes/" + name)
        if self.mode == "disk": self.moved["/Volumes/ReopenA"] = "/Volumes/ReopenB"
        return True
    def leads(self, disk, number): return "  somewhere"
    def red(self, x, y, held=""):
        for w in self.w:
            if w["at"] == (x, y): self.gone(w); return True
        return False
    def front(self): return self.f
    def docked(self): return any(w["dock"] for w in self.w)
    def bring(self, app): self.f = app
    def finder(self): self.f = "Finder"
    def end(self, app): pass
    def notice(self): return self.said
    def start(self): self.run, self.closed, self.said, self.f = True, [], [], "Finder"; return True
    def stop(self): self.run = False
    def put(self, key, on): self.opt = on if key == "finder.reopenTab" else self.opt
    def pids(self):
        if not self.away: return [str(self.pid)]
        if self.mode == "wakes" and self.run and self.opt: self.pids = lambda: [str(self.pid)]; self.pid, self.away = self.away + 1, 0; return []
        return []
    def again(self):
        self.pid += 1
        for w in self.w: self.n += 1; w["id"] = self.n
    def rename(self, a, b): os.makedirs(os.path.dirname(b), exist_ok=True); os.rename(a, b); self.moved.update({k: b for k, v in self.moved.items() if v == a}); self.moved[a] = b
    def allow(self, on): self.ok = on; return "2" if on else "0"
    def shot(self, name): pass
    def switch(self): self.opt = True; return True
M = Fake()
