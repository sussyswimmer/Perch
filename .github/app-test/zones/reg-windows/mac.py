# Temporary: the hands and eyes of this zone on a Mac. fake.py has the same ones for a made-up Mac.
import os, re, subprocess, time
OUT, HOME, D = os.environ.get("OUT", "/tmp"), os.path.expanduser("~"), "dev.perch.Perch"
WINS = '''set gap to character id 9
set nl to character id 10
tell application "Finder"
    set out to ""
    repeat with w in (get every Finder window)
        set p to "?"
        try
            set p to POSIX path of ((target of w) as alias)
        end try
        set out to out & (id of w) & gap & p & gap & (name of w) & gap & (collapsed of w) & nl & "=" & nl
    end repeat
    return out
end tell'''
class Mac:
    fake = False
    def sh(self, *a, t=25):
        try: r = subprocess.run([str(x) for x in a], capture_output=True, text=True, errors="replace", timeout=t)
        except subprocess.TimeoutExpired: print("   (no answer in %d s: %s)" % (t, " ".join(map(str, a))[:90])); return ""
        if r.returncode and r.stderr.strip() and a[0] != "pgrep": print("   (%s: %s)" % (a[0], r.stderr.strip()[:200]))
        return r.stdout.rstrip("\n")
    def nap(self, s): time.sleep(s)
    def tell(self, *lines): return self.sh("osascript", "-e", 'tell application "Finder"\n' + "\n".join(lines) + "\nend tell")
    def file(self, path): return '(POSIX file "' + path.replace("\\", "\\\\").replace('"', '\\"') + '" as alias)'
    def windows(self):
        """Finder's windows and tabs, front to back, without any help of Perch."""
        out = []
        for part in self.sh("osascript", "-e", WINS).split("\n=\n"):
            f = part.strip("\n").split("\t")
            if len(f) >= 4: out.append(dict(id=f[0], path=f[1].rstrip("/") or "/", name=f[2], dock=f[3] == "true"))
        return out
    def open(self, path, x=300, y=120):
        self.tell("make new Finder window to " + self.file(path), "set bounds of front Finder window to {%d,%d,%d,%d}" % (x, y, x + 700, y + 420), "activate"); time.sleep(1.5)
    def go(self, path): self.tell("set target of front Finder window to " + self.file(path)); time.sleep(1.3)
    def shut(self, path): self.tell("close Finder window id %s" % next((w["id"] for w in self.windows() if w["path"] == path), 0))
    def closeall(self): self.tell("close every window"); time.sleep(0.8)
    def key(self, *k): self.sh("puppet", "key", *k)
    def type(self, s): self.sh("puppet", "type", s)
    def red(self, x, y, held=""):
        p = self.sh("feye", "red", x, y).split()
        if len(p) != 2: return False
        self.sh("puppet", "click", p[0], p[1], 1, held); return True
    def front(self): return self.sh("puppet", "front")
    def docked(self): return "in the Dock" in self.sh("feye", "list")
    def bring(self, app): self.sh("open", "-a", app); time.sleep(1.5)
    def finder(self): self.tell("activate"); time.sleep(0.8)
    def end(self, app): self.sh("osascript", "-e", 'tell application "%s" to quit' % app); time.sleep(0.8)
    def notice(self):
        """What the notch says now, of the things this zone is about."""
        t = self.sh("puppet", "ax", D, "40")
        return sorted(set(re.findall(r'(No closed window to reopen|Could not ask Finder|Could not open the window|Reopening needs Accessibility|Allow Automation in System Settings)', t)))
    def perch(self): return self.sh("pgrep", "-x", "Perch").split()
    def start(self):
        self.sh("open", "-a", "/Applications/Perch.app", "--stdout", OUT + "/perch-out.log", "--stderr", OUT + "/perch-err.log")
        for _ in range(40):
            if self.perch(): break
            time.sleep(0.25)
        time.sleep(4)
        if self.front() == "Perch": self.key("cmd+w"); time.sleep(0.6)
        return bool(self.perch())
    def stop(self):
        self.sh("osascript", "-e", 'tell application id "%s" to quit' % D)
        for _ in range(40):
            if not self.perch(): return
            time.sleep(0.25)
        self.sh("killall", "-9", "Perch"); time.sleep(1)
    def put(self, key, on): self.sh("defaults", "write", D, key, "-bool", "true" if on else "false")
    def pids(self): return self.sh("pgrep", "-x", "Finder").split()
    def again(self): self.sh("killall", "Finder"); time.sleep(5)
    def rename(self, a, b): os.rename(a, b)
    def allow(self, on):
        db = HOME + "/Library/Application Support/com.apple.TCC/TCC.db"
        self.sh("sqlite3", db, "UPDATE access SET auth_value=%d WHERE service='kTCCServiceAppleEvents' AND client='%s' AND indirect_object_identifier='com.apple.finder'" % (2 if on else 0, D)); self.sh("killall", "tccd"); time.sleep(1.5)
        return self.sh("sqlite3", db, "SELECT auth_value FROM access WHERE service='kTCCServiceAppleEvents' AND client='%s' AND indirect_object_identifier='com.apple.finder'" % D)
    n = 500 # so that the names of these pictures are not those of the other parts
    def shot(self, name):
        Mac.n += 1; f = "%s/%03d-%s.png" % (OUT, Mac.n, name); self.sh("screencapture", "-x", f); print("   shot", os.path.basename(f))
    def quitfinder(self): self.sh("osascript", "-e", 'tell application "Finder" to quit')
    def launch(self): self.sh("open", "-a", "Finder"); time.sleep(3.5)
    def titles(self):
        """The titles of Finder's windows as Accessibility gives them, without asking Finder by a script."""
        return re.findall(r'AXWindow/AXStandardWindow "([^"]*)"', self.sh("feye", "list"))
    def image(self, name): self.sh("hdiutil", "create", "-quiet", "-size", "12m", "-fs", "HFS+", "-volname", name, "-ov", "/tmp/%s.dmg" % name, t=60); time.sleep(1.6)
    def attach(self, name):
        """Disk, number and birth of the top folder of that image."""
        self.sh("hdiutil", "attach", "-quiet", "-noautoopen", "/tmp/%s.dmg" % name, t=60); time.sleep(1.5)
        try: i = os.stat("/Volumes/" + name); return i.st_dev, i.st_ino, i.st_birthtime
        except OSError as e: print("   (%s)" % e); return None
    def eject(self, name):
        self.sh("hdiutil", "detach", "/Volumes/" + name, t=60); time.sleep(1)
        if os.path.exists("/Volumes/" + name): self.sh("hdiutil", "detach", "-force", "/Volumes/" + name, t=60); time.sleep(1)
        return not os.path.exists("/Volumes/" + name)
    def leads(self, disk, number): return self.sh("feye", "follow", disk, number)
    def switch(self):
        """The option of this zone, clicked on in Settings. True when it is on after that."""
        print(self.sh("bash", "-c", 'source .github/app-test/lib.sh; source .github/app-test/zones/cleaner/tools.sh; export PATH="$PWD/bin:$PATH"; pane Finder 1; w="⇧⌘T reopens a closed window"; for i in 1 2 3; do p=$(reach "value=\\"$w\\""); echo "   try $i, in front $(puppet front), the row at $p"; [ -n "$p" ] || continue; puppet click 1302 ${p#* }; sleep 1.5; v=$(defaults read $D finder.reopenTab); echo "   clicked, the option is $v"; [ "$v" = 1 ] && break; puppet click 1000 154; sleep 1; done', t=90))
        self.shot("switched"); self.sh("puppet", "key", "cmd+w"); time.sleep(0.6)
        return self.sh("defaults", "read", D, "finder.reopenTab") == "1"
