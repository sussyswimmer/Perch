# Temporary: the volume of Safari, moved in many ways. Beside each step stand three things: whether the step took place, what the page itself says,
# and how loud it is on a loop device outside Perch. safari.py SECONDS
import http.server, json, os, plistlib, re, signal, socketserver, struct, subprocess, sys, threading, time, urllib.parse, wave, math
OUT, HOME = os.environ["OUT"], os.path.expanduser("~")
HERE = os.path.dirname(os.path.abspath(__file__)); D = "dev.perch.Perch"; PORT = int(os.environ.get("HUSH_PORT", "8123"))
T0 = time.time(); LIMIT = float(sys.argv[1]) if len(sys.argv) > 1 else 600
def left(): return LIMIT - (time.time() - T0)
def log(*a): print(time.strftime("%H:%M:%S"), *a, flush=True)
def sh(*a, t=20):
    try: return subprocess.run([str(x) for x in a], capture_output=True, text=True, timeout=t, errors="replace").stdout.strip()
    except subprocess.TimeoutExpired: return ""
def do(*a, t=30):
    try: r = subprocess.run([HERE + "/do.sh", *map(str, a)], capture_output=True, text=True, timeout=t); return r.returncode == 0, r.stdout.strip()
    except subprocess.TimeoutExpired: return False, ""
def puppet(*a, t=20): return sh("puppet", *a, t=t)
def until(sec, what):
    end = time.time() + sec
    while time.time() < end:
        if what(): return True
        time.sleep(0.15)
    return bool(what())
PIC = [0]
def picture(name):
    PIC[0] += 1; f = "%s/s%02d-%s.png" % (OUT, PIC[0], re.sub(r"[^a-z0-9]+", "-", name.lower())[:60]); sh("screencapture", "-x", f, t=12); return os.path.basename(f)

# ---- the page, and its own word
os.makedirs(HOME + "/loud", exist_ok=True)
def tone(name, sec, hz=660, rate=48000, ch=2):
    """A steady tone. Each second of it is the same, so a long one is made quickly."""
    one = b"".join(struct.pack("<h", int(8000 * math.sin(i * 2 * math.pi * hz / rate))) * ch for i in range(rate))
    w = wave.open(HOME + "/loud/" + name, "wb"); w.setnchannels(ch); w.setsampwidth(2); w.setframerate(rate)
    for _ in range(sec): w.writeframes(one)
    w.close()
# a.wav starts over every five seconds, as in the older runs; long.wav never does during a round; one.wav does each second
tone("a.wav", 5); tone("one.wav", 1); tone("long.wav", 600, rate=22050, ch=1); tone("tone.wav", 2, hz=440)
SOURCE = ["long.wav"]
open(HOME + "/loud/i.html", "w").write("""<!doctype html><title>Loud page</title><body style="margin:0;height:640px;position:relative">
<audio id=a loop></audio>
<button aria-label="Play the tone" style="width:700px;height:500px;background:#fc0;font-size:40px" onclick="a.play().catch(e=>tell('refused-'+e.name))">Play the tone</button>
<button aria-label="Stop the tone" style="width:300px;height:500px;position:absolute;left:720px;top:0;font-size:40px" onclick="a.pause()">Stop</button>
<script>
a.src=location.search.slice(1)||'a.wav';
const me=Math.random().toString(36).slice(2,6), b=document.querySelector('button'); let n=0;
const word=()=>[a.paused?'stands':'plays',a.currentTime.toFixed(2),a.muted?0:a.volume,a.readyState,document.visibilityState,a.error?a.error.code:0].join(',');
const tell=e=>fetch('/e?'+me+','+e+','+word()).catch(()=>0);
setInterval(()=>{b.style.background=a.paused?'#fc0':'#6c6';fetch('/t?'+me+','+(n++)+','+word()).catch(()=>0)},250);
for(const e of ['play','playing','pause','waiting','stalled','ended','error','emptied','abort','seeked'])a.addEventListener(e,()=>tell(e));
tell('opened');
</script>""")
open(HOME + "/loud/l.html", "w").write("""<!doctype html><title>Loop page</title><body style="margin:0;height:640px">
<audio id=a src=one.wav loop></audio><button aria-label="Play the tone" style="width:700px;height:500px;background:#fc0;font-size:40px" onclick="a.play()">Play the tone</button>
<script>
const me=Math.random().toString(36).slice(2,6), b=document.querySelector('button'); let loops=0,stuck=0,last=0,still=0,n=0;
setInterval(()=>{const t=a.currentTime;
if(!a.paused){if(t<last-0.2)loops++;if(t===last){if(++still>=15){stuck++;still=0;a.pause();setTimeout(()=>a.play(),300)}}else still=0}last=t;
b.style.background=a.paused?'#fc0':'#6c6';b.textContent=loops+' times from the start, '+stuck+' times stuck';
if(n++%5==0)fetch('/l?'+[me,a.paused?'stands':'plays',loops,stuck,t.toFixed(2),document.visibilityState]).catch(()=>0)},100);
</script>""")
LOOPS = []
WORDS, EVENTS = [], []   # (time, page, state, place, volume, ready, visible, error)
class Page(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k): super().__init__(*a, directory=HOME + "/loud", **k)
    def log_message(self, *a): pass
    def do_GET(self):
        q = urllib.parse.unquote(self.path)
        if q[:3] == "/l?": LOOPS.append((time.time(), *q[3:].split(","))); self.send_response(204); self.end_headers(); return
        if q[:3] in ("/t?", "/e?"):
            p = q[3:].split(",")
            try:
                if q[1] == "t": WORDS.append((time.time(), p[0], p[2], float(p[3]), float(p[4]), int(p[5]), p[6], int(p[7])))
                else: EVENTS.append((time.time(), p[0], p[1], ",".join(p[2:])))
            except (IndexError, ValueError): pass
            self.send_response(204); self.end_headers(); return
        EVENTS.append((time.time(), "-", "GET " + q, self.headers.get("Range") or "")); r = re.match(r"bytes=(\d+)-(\d*)$", self.headers.get("Range") or "")
        if not (r and q.endswith("long.wav")): super().do_GET(); return
        # the long sound comes in pieces, as from any real server
        d = open(HOME + "/loud/long.wav", "rb").read(); x = int(r[1]); y = min(int(r[2] or len(d) - 1), len(d) - 1)
        self.send_response(206); self.send_header("Content-Type", "audio/x-wav"); self.send_header("Accept-Ranges", "bytes"); self.send_header("Content-Range", "bytes %d-%d/%d" % (x, y, len(d))); self.send_header("Content-Length", str(y - x + 1)); self.end_headers()
        try: self.wfile.write(d[x:y + 1])
        except OSError: pass
class Serve(socketserver.ThreadingTCPServer): allow_reuse_address = True; daemon_threads = True
threading.Thread(target=Serve(("127.0.0.1", PORT), Page).serve_forever, daemon=True).start()
def page(a, b):
    """What the pages say between two moments: plays when one of them plays and its place in the sound moves on; else stands, or no word."""
    x = [v for v in WORDS if a - 0.1 <= v[0] <= b + 0.1]; words = []
    for one in {v[1] for v in x}:
        y = [v for v in x if v[1] == one]
        if len(y) < 2: continue
        words.append("stands" if any(v[2] != "plays" for v in y) else "stuck at %.2f" % y[-1][3] if len({v[3] for v in y}) < 2 else "volume %.2f" % y[-1][4] if y[-1][4] < 0.99 else "plays")
    return "plays" if "plays" in words else sorted(words, key=lambda w: w == "stands")[0] if words else "no word"
def said(a, b): return " ".join("%+.1f:%s" % (t - a, e) for t, _, e, _ in EVENTS if a <= t <= b)[:300]

# ---- how loud it is, outside Perch
LEVELS = []
class Ear:
    p = None
    def on(self):
        if self.p: return
        self.p = subprocess.Popen(["sound", "ear", "LoopIn"], stdout=subprocess.PIPE, text=True); p = self.p
        def read():
            for l in p.stdout:
                try: t, v, n = l.split(); LEVELS.append((float(t), float(v), int(n)))
                except ValueError: pass
        threading.Thread(target=read, daemon=True).start(); until(4, lambda: LEVELS and time.time() - LEVELS[-1][0] < 0.5)
    def off(self):
        if self.p: self.p.terminate(); self.p.wait(); self.p = None
EAR, ALWAYS = Ear(), [False]
def level(a, b):
    x = sorted(v for t, v, n in LEVELS if a <= t <= b and n > 0); return (x[len(x) // 2], x[0], x[-1], len(x)) if x else (None, None, None, 0)
def hear(sec):
    EAR.on(); a = time.time(); time.sleep(sec); b = time.time()
    if not ALWAYS[0]: EAR.off()
    return a, b, level(a + 0.15, b)

# ---- Perch, Safari
def pid(): return sh("pgrep", "-x", "Perch").split("\n")[0]
STARTS = [0]
def start():
    STARTS[0] += 1
    sh("defaults", "write", D, "didFirstRun", "-bool", "true")
    subprocess.run(["open", "-a", "/Applications/Perch.app", "--stdout", OUT + "/perch-out.log", "--stderr", OUT + "/err-safari-%d.log" % STARTS[0]]); until(10, pid); time.sleep(2.2); do("closewin"); return pid()
def quit_(wait=True):
    subprocess.Popen(["osascript", "-e", 'tell application id "%s" to quit' % D], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return until(10, lambda: not pid()) if wait else True
def kill():
    p = pid()
    if p: os.kill(int(p), signal.SIGKILL)
    return until(3, lambda: not pid())
def gone():
    if pid() and not quit_(): kill()
def kept():
    try: d = plistlib.loads(subprocess.run(["defaults", "export", D, "-"], capture_output=True).stdout).get("sound.levels") or b"{}"; m = json.loads(d)
    except Exception: m = {}
    for k, v in m.items():
        if k.endswith("Safari.app") or "WebKit" in k: return v
    return None
def front(): return puppet("front")
def safari():
    for _ in range(3):
        if front() == "Safari": return True
        sh("open", "-a", "Safari"); until(3, lambda: front() == "Safari")
    return front() == "Safari"
def play(on=True):
    """The page is made to play, or to stand. True when it says so."""
    want = "plays" if on else "stands"
    def now(): t = time.time(); return page(t - 0.8, t) == want
    for _ in range(3):
        if now(): return True
        safari(); puppet("click", 350 if on else 930, 400); 
        if until(4, now): return True
    return False
def open_page():
    seen = len(EVENTS); sh("open", "-a", "Safari", "http://127.0.0.1:%d/i.html?%s" % (PORT, SOURCE[0]))
    ok = until(25, lambda: any(e == "opened" for _, _, e, _ in EVENTS[seen:])); time.sleep(1.2); log("  page opened %s, %s" % (ok, sh("hand", "frame", "Safari", 60, 60, 1050, 800)[:90])); return ok
def helper():
    m = re.search(r"com\.apple\.WebKit\.GPU (\d+)", sh("sound", "plays")); return m[1] if m else ""
def ears(*a, t=20):
    f = HOME + "/zone/ears.txt"
    try: os.remove(f)
    except OSError: pass
    a = [f if x == "FILE" else str(x) for x in a]
    try: subprocess.run(["open", "-n", "-g", "-W", "-a", HOME + "/Applications/Ears.app", "--args", *a], timeout=t, capture_output=True)
    except subprocess.TimeoutExpired: pass
    try: return open(f).read().strip()
    except OSError: return "no answer"

# ---- judging
C = dict(steps=0, moves=0, PASS=0, FAIL=0, VOID=0, silent=0, stands=0); BASE = [0.0]; LAST = [""]; SILENT = []
def verdict(kind, text): C["steps"] += 1; C[kind] += 1; print("%s %s %s" % (time.strftime("%H:%M:%S"), kind, text), flush=True)
def diagnose(name, want):
    """Safari is silent and should not be: what is it?"""
    C["silent"] += 1; n = C["silent"]; a = time.time() - 12; log("  SILENT (%s). pictures: %s" % (name, picture("silent-%d-%s" % (n, name)))); g = helper()
    log("  the page's own events in the last 12 s:", said(a, time.time()) or "none"); log("  sounds open:", sh("sound", "plays"))
    if n <= 3: print("\n".join("    " + l for l in sh("sound", "who").split("\n") if "WebKit" in l or "Perch" in l or "Safari" in l or "plays 1" in l)); print("    windows of Safari: " + puppet("windows", "Safari")[:300])
    before = ALWAYS[0]; EAR.on(); ALWAYS[0] = True; time.sleep(0.5)
    pl = subprocess.Popen(["afplay", HOME + "/loud/tone.wav"]); x, y, l = hear(1.8); pl.wait(); log("  another program that plays now is heard at %s: %s" % (l[0], "the loop device works" if (l[2] or 0) > 0.05 else "THE LOOP DEVICE ITSELF IS SILENT"))
    if g: log("  what the helper of Safari (%s) sends, heard before Perch and before the loop device:" % g, ears("listen", g, 2, "FILE").replace("\n", " "))
    if n <= 4:
        f = "%s/macos-%d.txt" % (OUT, n)
        r = subprocess.run(["log", "show", "--last", "40s", "--style", "compact", "--predicate", '(process == "coreaudiod" OR process CONTAINS "WebKit.GPU" OR process == "Perch" OR process == "audiomxd") AND NOT eventMessage CONTAINS "Volume"'], capture_output=True, text=True, timeout=60, errors="replace").stdout if os.path.exists("/usr/bin/log") else ""
        open(f, "w").write("\n".join(r.split("\n")[-2500:]))
    def now(label):
        time.sleep(1.2); x, y, l = hear(1.4); log("  after %s: %s, the page %s" % (label, l[0], page(x, y))); return (l[0] or 0) > 0.012 and page(x, y) == "plays"
    back = "nothing"
    if now("waiting"): back = "time"
    elif pid() and (gone() or now("Perch had quit")): back = "Perch quitting"
    elif play(False) is not None and play(True) and now("the page stood and played again"): back = "a pause of the page"
    else:
        safari(); puppet("key", "cmd+r"); time.sleep(2.5)
        if play(True) and now("the page was loaded again"): back = "loading the page again"
        else:
            restart_safari()
            if now("Safari was opened again"): back = "opening Safari again"
    SILENT.append((name, back)); log("  what brought the sound back:", back); ALWAYS[0] = before
    if not before: EAR.off()
    if back == "a pause of the page" or back == "loading the page again" or back == "opening Safari again": LAST[0] = "Safari stayed silent without Perch"
def check(name, want, settle=1.3, sec=1.7, happened=True, why=""):
    """want: the part of the full loudness that is right here."""
    time.sleep(settle); a, b, (m, lo, hi, n) = hear(sec); word = page(a, b); need = BASE[0] * want
    text = "%s: heard %s (%s to %s) of %.3f, right is %.3f; the page %s; Perch %s" % (name, m, lo, hi, BASE[0], need, word, "runs" if pid() else "is closed")
    if not happened: verdict("VOID", text + ". The step itself did not take place. " + why); return False
    if m is None: verdict("VOID", text + ". Nothing was measured"); return False
    if word != "plays":
        C["stands"] += 1; verdict("VOID", text + ". The page itself does not play; its events: " + (said(a - 8, b) or "none")); play(True); SL[0] = None; return False
    ok = m <= 0.003 if want == 0 else abs(m - need) <= need * 0.25 + 0.002
    verdict("PASS" if ok else "FAIL", text)
    if not ok and want > 0 and m < need * 0.4: diagnose(name, need); SL[0] = None; return False
    return ok
SL = [None]
def mixer():
    ok, r = do("mixer"); m = re.search(r"\[(-?\d+),(-?\d+) (\d+)x(\d+)\]", r); SL[0] = tuple(map(int, m.groups())) if m else None
    if m and "Graphics" in r: log("  the line is called:", r[:60])
    return ok
def at(v): x, y, w_, h = SL[0]; return round(x + 8 + (w_ - 16) * v / 2), round(y + h / 2)
def slider(name, act, wait=0.25):
    """Moves the slider with act(), says what Perch keeps now and whether that changed."""
    if not pid(): start()
    if not SL[0] and not mixer(): return None, "the mixer did not open"
    if not SL[0]: return None, "Safari has no slider here"
    was = kept(); act(); time.sleep(wait); until(1.5, lambda: kept() != was); k = kept(); C["moves"] += 1
    return (1.0 if k is None else k), "kept %s, before %s" % (k if k is None else round(k, 3), was if was is None else round(was, 3))
def jump(v): return lambda: puppet("click", *at(v))
def drag(a, b, sec, hold=0.2): return lambda: puppet("drag", *at(a), *at(b), sec, hold)
def moved(name, act, about, **k):
    """A step of the slider: the level Perch keeps then is what Safari has to have."""
    if not HAS[0]: return check(name + " (no slider for Safari here: nothing was moved)", 1, settle=0.6, sec=1.2)
    v, why = slider(name, act)
    return check("%s to %s" % (name, "?" if v is None else "%.0f %%" % (v * 100)), v if v is not None else 1, happened=v is not None and abs(v - about) <= 0.09, why=why, **k)
def restart_safari():
    sh("osascript", "-e", 'tell application "Safari" to quit'); until(6, lambda: not sh("pgrep", "-x", "Safari")); sh("pkill", "-9", "-x", "Safari"); time.sleep(1); open_page(); return play(True)
HAS = [False]
def ready(name):
    if not play(True): restart_safari()
    t = time.time(); return page(t - 0.8, t) == "plays"
def level_now(): k = kept(); return 1.0 if k is None else k

def fresh(k):
    """As in the run where it went wrong: Safari plays, Perch is opened, the mixer, one click on the slider."""
    gone(); sh("defaults", "delete", D, "sound.levels"); ready("fresh")
    x, y, l = hear(1.5); BASE[0] = l[0] if l[0] and l[0] > 0.1 and page(x, y) == "plays" else BASE[0]
    log("round %d: without Perch %s, the page %s, helper %s" % (k, l[0], page(x, y), helper()))
    if BASE[0] < 0.1: verdict("VOID", "Safari cannot be heard before anything was done; the page %s; %s" % (page(x, y), picture("no-start"))); return False
    start(); check("Perch was opened, nothing is set", 1, settle=0.4, happened=bool(pid()))
    if not pid(): start()
    up = mixer(); HAS[0] = bool(SL[0])
    if not up: log("  the mixer did not open", picture("no-mixer"))
    if k <= 2: picture("mixer-%d" % k)
    moved("one click on the slider", jump(0.2), 0.2); do("closepanel"); SL[0] = None; return True
def many(k):
    mixer(); moved("a slow drag up", drag(level_now(), 0.6, 3), 0.6); moved("a slow drag to nothing", drag(0.6, 0, 2), 0); moved("a drag up from nothing", drag(0, 0.4, 0.8), 0.4)
    def wild():
        for v, z in ((0.4, 1.6), (1.6, 0.1), (0.1, 1.2), (1.2, 0), (0, 0.9), (0.9, 0.3)): puppet("drag", *at(v), *at(z), 0.2, 0.02)
    moved("six quick drags", wild, 0.3)
    if HAS[0]:
        if not SL[0]: mixer()
        ok = "->" in puppet("axpress", "Mute Safari"); check("the speaker button: muted", 0, happened=ok)
        if not SL[0]: mixer()
        ok = "->" in puppet("axpress", "Unmute Safari"); check("the speaker button: on again", level_now(), happened=ok)
    do("closepanel"); SL[0] = None
    stood = play(False); mixer(); v, why = slider("", jump(0.5)) if HAS[0] else (1.0, ""); do("closepanel"); SL[0] = None; again = play(True)
    check("moved while the page stood, then it plays again", v if v is not None else 1, happened=stood and again and v is not None and (not HAS[0] or abs(v - 0.5) < 0.09), why="%s; stood %s, plays again %s" % (why, stood, again))
def ends(k):
    mixer(); moved("one click", jump(0.2), 0.2)
    def mid(end):
        if not pid(): start()
        if SL[0] or mixer():
            p = subprocess.Popen(["puppet", "drag", *map(str, at(0.2)), *map(str, at(0.9)), "2.4", "0.1"]) if SL[0] else None
            time.sleep(1.3); end(); ok = until(18, lambda: not pid())   # macOS lets go of the slider first
            if p: p.wait()
            SL[0] = None; return ok
        return False
    ok = mid(lambda: quit_(False)); check("Perch was quit in the middle of a drag", 1, happened=ok); start(); check("Perch was opened again", level_now(), happened=bool(pid()))
    ok = kill(); check("Perch was killed", 1, happened=ok); start(); check("Perch was opened after that", level_now(), happened=bool(pid()))
    ok = mid(kill); check("Perch was killed in the middle of a drag", 1, happened=ok); start(); mixer(); moved("one click after that", jump(0.25), 0.25); do("closepanel"); SL[0] = None
def pages(k):
    play(False); n = len(EVENTS); ok = open_page() and play(True); check("a new tab plays", level_now(), happened=ok); safari(); puppet("key", "cmd+w"); time.sleep(0.8)
    ok = restart_safari(); check("Safari was quit and opened", level_now(), happened=ok)
    g = helper(); ok = bool(g) and (os.kill(int(g), signal.SIGKILL) or True); time.sleep(1); safari(); puppet("key", "cmd+r"); time.sleep(2); ok = play(True) and ok; check("Safari's helper was replaced (%s, now %s)" % (g, helper()), level_now(), happened=ok and helper() != g)
    gone(); check("Perch has quit", 1, happened=not pid())
def cycles():
    """macOS's tap by itself: Perch's own code takes the sound of the helper and gives it back, without Perch."""
    gone(); ready("cycles"); EAR.on(); keep = ALWAYS[0]; ALWAYS[0] = True; time.sleep(0.4); g = helper()
    x, y, l = hear(1.0); b = l[0] or 0; log("  Perch's own sound code without Perch: helper %s, before %s, the page %s" % (g, l[0], page(x, y)))
    total = quiet = back = stood = deaf = 0; bad = []
    for kind, n, times in (("close", 12, 1), ("twice", 5, 1), ("exit", 1, 3), ("kill", 1, 3)):
        for _ in range(times):
            r = ears("cycle", g, n, 0.19, "FILE", kind, t=n * 3 + 15); at_ = {}
            for l in r.split("\n"):
                p = l.split()
                if len(p) >= 3 and p[0].isdigit(): at_[(int(p[0]), p[1])] = float(p[2]); deaf += l.endswith("heard 0")
            if kind in ("exit", "kill"): time.sleep(1.2)
            for i in range(n):
                if (i, "taken") not in at_: bad.append("%s %d: not taken" % (kind, i)); continue
                total += 1; a, z = at_[(i, "taken")], at_.get((i, "give"), at_[(i, "taken")] + 0.9); m = level(a + 0.3, z)[0]; e = at_.get((i, "given"), z); f = level(e + 0.35, e + 0.9)[0]; w1 = page(a, e + 0.9)
                if w1 != "plays": stood += 1; bad.append("%s %d: the page %s" % (kind, i, w1)); continue
                q = m is not None and abs(m - b * 0.19) <= b * 0.19 * 0.3 + 0.002; k = f is not None and f > b * 0.7; quiet += q; back += k
                if not (q and k): bad.append("%s %d: taken %s, given back %s" % (kind, i, m, f))
    if b < 0.1 or total == 0: verdict("VOID", "Perch's own sound code without Perch: Safari was not heard before it (%s), %d times taken" % (b, total))
    else: verdict("PASS" if back == total - stood and back else "FAIL" if total - stood else "VOID", "Perch's own sound code without Perch: %d times taken; %d at 19 %%, %d as loud as before when given back, %d times the page stood; deaf %d. %s" % (total, quiet, back, stood, deaf, "; ".join(bad)[:600]))
    x, y, l = hear(1.2); ALWAYS[0] = keep
    if (l[0] or 0) < b * 0.5 and page(x, y) == "plays": diagnose("after Perch's own sound code without Perch", b)

def loops(name, sec, device=None):
    """A sound that starts over each second, as a page with loop does: how often it does not start again."""
    if device: log("  ", sh("sound", "default", device))
    sh("open", "-a", "Safari", "http://127.0.0.1:%d/l.html" % PORT); n = len(LOOPS); until(20, lambda: len(LOOPS) > n + 2); time.sleep(1); safari(); a = time.time()
    plays = lambda: bool(LOOPS) and LOOPS[-1][2] == "plays" and time.time() - LOOPS[-1][0] < 2
    for _ in range(4):
        puppet("click", 350, 400)
        if until(4, plays): break
    b = time.time()
    while time.time() - b < sec: time.sleep(1)
    x = [v for v in LOOPS if v[0] > b and v[1] == LOOPS[-1][1]] if LOOPS else []
    if len(x) < sec: log("VOID LOOPS %s: the page said nothing (%d words)" % (name, len(x)))
    else: log("LOOPS %s: from the start again %s times, stuck at the start %s times; the page %s, %s; %s; %s" % (name, x[-1][3], x[-1][4], x[-1][2], x[-1][6], "Perch runs, kept %s" % kept() if pid() else "Perch is closed", picture("loops-" + name)))
    safari(); puppet("key", "cmd+w"); time.sleep(0.7)
if len(sys.argv) > 2 and sys.argv[2] == "loops":
    # Nothing of Perch has run yet and nobody has taken the sound of Safari.
    loops("before Perch, on the loop device", LIMIT * 0.55); loops("before Perch, on the Mac's own output", LIMIT * 0.45, "Apple Virtual Sound Device"); sh("sound", "default", "LoopOut"); sh("pkill", "-x", "Safari"); sys.exit(0)

# ---- the run
sh("pkill", "-x", "TextEdit"); gone(); sh("defaults", "write", D, "sound.mixer", "-bool", "true"); sh("defaults", "delete", D, "sound.levels")
_, _, l = hear(1); log("silence at first:", l)
for name in ("long.wav", "a.wav"):
    SOURCE[0] = name; open_page(); ok = play(True)
    if ok: break
log("the page plays %s: %s" % (SOURCE[0], ok)); time.sleep(1); x, y, l = hear(1.5); BASE[0] = l[0] or 0; log("Safari without Perch: %s, the page %s, helper %s, %s" % (l, page(x, y), helper(), picture("safari-plays")))
g = helper(); one = ears("listen", g, 1.5, "FILE") if g else "no helper"; play(False); time.sleep(0.5); two = ears("listen", g, 1.5, "FILE") if g else "no helper"; play(True)
log("the ear before the loop device: while the page plays: %s; while it stands: %s (it is of use only when that is 1 and 0)" % (one, two))
def safe(f, k):
    try: f(k)
    except Exception as e: import traceback; traceback.print_exc(); verdict("VOID", "%s broke off: %r" % (f.__name__, e))
k = 0
while left() > 60:
    k += 1; ALWAYS[0] = k % 2 == 0   # every second round the loop device is listened to without a break, in the others only for each step, as in the older runs
    if ALWAYS[0]: EAR.on()
    else: EAR.off()
    safe(fresh, k)
    if BASE[0] < 0.1:
        if k >= 4: break
        restart_safari(); continue
    if left() > 75: safe(many, k)
    if left() > 80: safe(ends, k)
    if left() > 55: safe(pages, k)
    if k == 1 and left() > 90: safe(lambda _: cycles(), k)
    if k == 1 and left() > 330:
        gone(); start(); mixer(); v, why = slider("", jump(0.2)); do("closepanel"); SL[0] = None; log("  the slider for the loops:", v, why)
        safe(lambda _: loops("with Safari at 20 % in Perch", 130), k); gone(); safe(lambda _: restart_safari(), k)
gone(); EAR.off(); sh("pkill", "-x", "Safari"); sh("defaults", "delete", D, "sound.levels"); sh("defaults", "write", D, "sound.mixer", "-bool", "false")
open(OUT + "/ear.txt", "w").write("\n".join("%.3f %.4f %d" % v for v in LEVELS)); open(OUT + "/page.txt", "w").write("\n".join("%.3f %s %s %s" % v for v in EVENTS) + "\n" + "\n".join(" ".join(map(str, v)) for v in WORDS))
log("rounds %d, steps %d: right %d, wrong %d, void %d; the slider was moved %d times; silent %d times %s; the page stood by itself %d times" % (k, C["steps"], C["PASS"], C["FAIL"], C["VOID"], C["moves"], C["silent"], SILENT, C["stands"]))
sys.exit(min(C["FAIL"], 100))
