# Temporary: the made-up AI service of the test Mac, and the pages Swoop works on. Everything is written to events.jsonl.
import http.server, json, os, sys, threading, time, urllib.parse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.dont_write_bytecode = True
import pages
sys.path.insert(1, os.path.dirname(os.path.abspath(__file__)))
import answers
OUT = os.environ["OUT"]; LOG = open(OUT + "/events.jsonl.txt", "a", buffering=1); lock = threading.RLock()
S = {"plan": [], "i": 0, "n": 0, "nav": "blank", "geo": {}, "over": True, "swap": 0}
OWN = {"open_app", "open_url", "ask_user"}
def note(kind, **more):
    with lock: LOG.write(json.dumps({"t": round(time.time(), 3), "kind": kind, **more}, ensure_ascii=False) + "\n")
def turns(name):
    out = []
    for key, how, want, says in pages.PAGES[name][1]:
        el = {"name": "left_click", "input": {"el": key}}
        calls = [el] + ([{"name": "key", "input": {"text": "Return"}}] if how == "return" else [{"name": "type", "input": {"text": how[5:]}}] if how.startswith("type:") else [])
        if how == "only": calls = [{"name": "key", "input": {"text": "Return"}}]
        out.append({"case": key, "page": name, "how": how, "want": want, "says": says, "calls": calls})
    if name in pages.LATER: out[0]["delay"] = pages.LATER[name]
    return out + [{"text": "Over %s." % name}]
def results(body):
    found = []
    for m in body.get("messages", [])[-1:]:
        for c in (m["content"] if isinstance(m["content"], list) else []):
            if c.get("type") == "tool_result": found.append(" ".join(x.get("text", "(picture)") for x in c["content"]) if isinstance(c["content"], list) else str(c["content"]))
    for c in body.get("input", []) if isinstance(body.get("input"), list) else []:
        if str(c.get("type", "")).endswith("_output"): found.append(str(c.get("output"))[:300])
    return found
def words(body):
    last = (body.get("messages") or [{}])[-1].get("content", ""); last = last if isinstance(last, list) else [{"text": last}]
    more = [c for i in body.get("input", []) if isinstance(i, dict) and i.get("role") == "user" for c in (i["content"] if isinstance(i["content"], list) else [{"text": i["content"]}])] if isinstance(body.get("input"), list) else []
    return [c["text"][:300] for c in last + more if isinstance(c.get("text"), str)]
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, code, body, kind="application/json", more={}):
        body = body if isinstance(body, bytes) else body.encode()
        try:
            self.send_response(code); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(body))); self.send_header("Cache-Control", "no-store")
            for k, v in more.items(): self.send_header(k, str(v))
            self.end_headers(); self.wfile.write(body)
        except OSError: note("hung up", at=self.path)
    def do_GET(self):
        u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query))
        if u.path == "/nav": return self.out(200, S["nav"], "text/plain")
        if u.path == "/hit": note("hit", page=q["p"], what=q.get("x", "")); return self.out(200, "ok", "text/plain")
        if u.path == "/setnav": S["geo"].pop(q["p"], None); S["nav"] = q["p"]; return self.out(200, "ok", "text/plain")
        if u.path == "/ready": return self.out(200, "yes" if len(S["geo"].get(q["p"], {})) else "no", "text/plain")
        if u.path == "/where": return self.out(200, " ".join(map(str, S["geo"].get(q["p"], {}).get(q["k"], []))), "text/plain")
        if u.path == "/run":
            with lock: S.update(plan=turns(q["p"]), i=0, over=False)
            note("run", page=q["p"], browser=q.get("b", "")); return self.out(200, str(len(S["plan"])), "text/plain")
        if u.path == "/state": return self.out(200, "%d %d %d" % (S["i"], len(S["plan"]), S["n"]), "text/plain")
        if u.path == "/art.png": note("art"); return self.out(200, answers.picture(), "image/png")
        if u.path == "/swap": return self.out(200, "yes" if 0 < S["swap"] < time.time() else "no", "text/plain")
        if u.path == "/note": note("note", what=q["x"]); return self.out(200, "ok", "text/plain")
        name = q.get("p", "blank")
        self.out(200, pages.page(name) if name in pages.PAGES else "<!doctype html><title>Blank</title><p>Blank<script>setInterval(()=>fetch('/nav').then(r=>r.text()).then(n=>{if(n&&n!='blank')location.replace('/page?p='+n)}).catch(()=>{}),200)</script>", "text/html; charset=utf-8")
    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length", 0))); u = urllib.parse.urlparse(self.path); q = dict(urllib.parse.parse_qsl(u.query))
        if u.path == "/geo": S["geo"][q["p"]] = json.loads(raw); note("geo", page=q["p"], places=len(S["geo"][q["p"]])); return self.out(200, "ok", "text/plain")
        if u.path == "/plan":
            with lock: S.update(plan=json.loads(raw), i=0, over=False)
            note("plan", turns=len(S["plan"])); return self.out(200, "ok", "text/plain")
        body = json.loads(raw); key = self.headers.get("x-api-key") or self.headers.get("authorization") or ""
        with lock: S["n"] += 1; n = S["n"]
        note("ask", n=n, at=u.path, key=key[-8:], stream=bool(body.get("stream")), model=body.get("model"), results=results(body), words=words(body), messages=len(body.get("messages", body.get("input", [])) or []))
        if body.get("stream") and u.path.endswith("/messages"): return self.stream(n, " ".join(words(body)))
        with lock:
            plan = S["plan"] or [{"text": "Nothing to do."}]; t = json.loads(json.dumps(plan[min(S["i"], len(plan) - 1)])); S["i"] += 1
        here = S["geo"].get(S["nav"], {}); found = True
        for c in t.get("calls", []):
            el = c["input"].pop("el", None)
            if el is not None:
                if el in here: c["input"]["coordinate"] = here[el]
                else: found = False
        S["swap"] = time.time() + 1.3 if t.get("how") == "swap" else 0
        if t.get("how") == "swap": open("/tmp/answer", "w").write("slow")
        elif t.get("how") == "yes" or t.get("allow"): open("/tmp/answer", "w").write("yes")
        elif os.path.exists("/tmp/answer"): os.remove("/tmp/answer")
        if t.get("delay"): time.sleep(t["delay"])
        note("answer", n=n, found=found, **{k: v for k, v in t.items() if k in ("case", "page", "how", "want", "says", "text", "status", "calls", "tag")})
        if not found: t["calls"] = [{"name": "wait", "input": {"duration": 0.1}}]
        if t.get("status", 200) != 200: return self.out(t["status"], json.dumps(t["body"]), more=t.get("headers", {}))
        calls = t.get("calls", [])
        if u.path.endswith("/responses"):
            items = [{"type": "reasoning", "id": "rs_%d" % n, "summary": [], "encrypted_content": "sealed%d" % n}]
            if t.get("text"): items.append({"type": "message", "id": "msg_%d" % n, "role": "assistant", "phase": "commentary" if calls or "actions" in t else "final_answer", "content": [{"type": "output_text", "text": t["text"], "annotations": []}]})
            if "actions" in t: items.append({"type": "computer_call", "id": "cu_%d" % n, "call_id": "call_%d" % n, "status": "completed", "actions": t["actions"], "pending_safety_checks": []})
            return self.out(200, json.dumps({"id": "resp_%d" % n, "status": "completed", "output": items}))
        blocks = [{"type": "thinking", "thinking": t.get("note", ""), "signature": "sig"}]
        if t.get("text"): blocks.append({"type": "text", "text": t["text"]})
        for k, c in enumerate(calls):
            one = {"type": "tool_use", "id": "toolu_%d_%d" % (n, k), "name": c["name"], "input": c["input"]}
            if c["name"] not in OWN: one["toolset_name"] = "computer"
            blocks.append(one)
        self.out(200, json.dumps({"id": "msg_%d" % n, "type": "message", "role": "assistant", "content": blocks, "stop_reason": "tool_use" if calls else "end_turn", "usage": {"input_tokens": 1, "output_tokens": 1}}))
    def ev(self, d): self.wfile.write(("event: %s\ndata: %s\n\n" % (d["type"], json.dumps(d))).encode()); self.wfile.flush()
    def stream(self, n, said):
        last = said.split()[-1] if said.split() else ""
        if last == "refused":
            time.sleep(2); note("stream", n=n, said=last, status=401)
            return self.out(401, json.dumps({"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}}))
        pieces, wait = {"short": (["Two ", "and ", "two ", "are ", "four."], .5), "long": (["word%d " % i for i in range(60)], .2), "burst": (["word%d " % i for i in range(600)], .01), "again": (["The ", "second ", "answer."], .2)}.get(last) or answers.answer(last) or (["Fine."], 0)
        with open(OUT + "/answer-%s.txt" % last, "w", encoding="utf-8") as f: f.write("".join(pieces))
        note("stream", n=n, said=last); sent = 0
        try:
            self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.end_headers()
            self.ev({"type": "message_start", "message": {"id": "m%d" % n, "type": "message", "role": "assistant", "model": "claude-opus-5-5", "content": []}}); time.sleep(.6)
            self.ev({"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}})
            time.sleep(answers.BEFORE.get(last, 0)); begun = time.time()
            for p in pieces: self.ev({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": p}}); sent += 1; time.sleep(max(0, begun + sent * wait - time.time()))
            how, later = answers.ENDS.get(last, ("end_turn", 0)); time.sleep(later)
            if how == "error": self.ev({"type": "error", "error": {"type": "overloaded_error", "message": "Overloaded"}}); note("stream over", n=n, said=last, pieces=sent, broke=True); return
            self.ev({"type": "content_block_stop", "index": 0}); self.ev({"type": "message_delta", "delta": {"stop_reason": how}, "usage": {"output_tokens": 9}}); self.ev({"type": "message_stop"})
            note("stream over", n=n, said=last, pieces=sent)
        except OSError: note("hung up", n=n, said=last, pieces=sent)
http.server.ThreadingHTTPServer.daemon_threads = True
note("ready"); http.server.ThreadingHTTPServer(("127.0.0.1", 8099), H).serve_forever()
