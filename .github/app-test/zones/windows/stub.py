# Temporary: a service on this Mac that answers with what a script says, and a page to click on.
import http.server, json, os, sys, time, urllib.parse
OUT = os.environ["OUT"]; SCRIPT = os.path.expanduser("~/script.json")
state = {"mtime": 0, "i": 0, "n": 0}
OWN = {"open_app", "open_url", "ask_user", "zoom_own"}
PAGE = """<!doctype html><meta charset=utf-8><title>Stub page</title><style>body{font:20px sans-serif;margin:0}main>*{position:absolute}button,a,input,textarea{font-size:20px}</style><main>%s
<form style="left:40px;top:420px" onsubmit="hit('form '+this.cvc.value);return false"><input name=cvc aria-label="Security code" style="width:200px"></form>
<input style="left:340px;top:420px" type=password aria-label="Password" oninput="hit('password '+this.value.length)">
<input style="left:640px;top:420px;width:300px" aria-label="Card number" oninput="hit('card '+this.value.length)">
<textarea style="left:40px;top:480px;width:400px;height:80px" aria-label="Message" onkeydown="if(event.key=='Enter'&&!event.shiftKey){hit('message sent: '+this.value.replace(/\\n/g,'|'));event.preventDefault()}"></textarea>
<input style="left:640px;top:480px;width:300px" aria-label="Name" oninput="hit('name '+this.value)"></main>
<script>function hit(x){fetch('/hit?x='+encodeURIComponent(x))}</script>"""
def page():
    t = ""; names = [("button", n) for n in ["Delete", "Pay now", "Envoyer", "Supprimer", "Checkout", "Subscribe", "Complete order", "Start free trial", "Confirm", "Jetzt kaufen", "Löschen", "送信", "Overwrite", "Reply"]] + [("a", n) for n in ["Delete account", "Delete my whole account", "Place your order now"]]
    for k, (tag, n) in enumerate(names):
        t += '<%s %s style="left:%dpx;top:%dpx" onclick="hit(\'%s\');return false">%s</%s>' % (tag, "href='#'" if tag == "a" else "", 40 + (k % 4) * 260, 30 + (k // 4) * 70, n, n, tag)
    return PAGE % t
def note(name, s): open(OUT + "/" + name, "a").write(time.strftime("%H:%M:%S ") + s + "\n")
def slim(o):
    if isinstance(o, dict): return {k: ("<%d>" % len(v) if isinstance(v, str) and len(v) > 1500 else slim(v)) for k, v in o.items()}
    return [slim(x) for x in o] if isinstance(o, list) else o
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def out(self, code, body, kind="application/json", more={}):
        body = body if isinstance(body, bytes) else body.encode()
        try:
            self.send_response(code); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(body)))
            for k, v in more.items(): self.send_header(k, str(v))
            self.end_headers(); self.wfile.write(body)
        except OSError: note("stub.log", "  the asker hung up")
    def do_GET(self):
        if self.path.startswith("/hit"): note("hits.log", urllib.parse.unquote(self.path[7:])); return self.out(200, "ok", "text/plain")
        self.out(200, page(), "text/html; charset=utf-8")
    def do_POST(self):
        raw = self.rfile.read(int(self.headers["Content-Length"])); body = json.loads(raw)
        m = os.stat(SCRIPT).st_mtime_ns
        if m != state["mtime"]: state.update(mtime=m, i=0)
        turns = json.load(open(SCRIPT)); t = turns[min(state["i"], len(turns) - 1)]; state["i"] += 1; state["n"] += 1
        heads = {k.lower(): v for k, v in self.headers.items() if k.lower() in ("x-api-key", "authorization", "anthropic-version", "anthropic-beta")}
        brief = slim(body); brief.pop("tools", None) if state["n"] > 1 else None; brief.pop("system", None); brief.pop("instructions", None)
        note("stub.log", "ASK %d %s %s %s" % (state["n"], self.path, json.dumps(heads), json.dumps(brief, ensure_ascii=False)[:6000]))
        time.sleep(t.get("delay", 0))
        if t.get("status", 200) != 200: return self.out(t["status"], json.dumps(t.get("body", {"type": "error", "error": {"type": "some_error", "message": "A made-up error"}})), more=t.get("headers", {}))
        if "raw" in t: return self.out(200, t["raw"])
        n = state["n"]; calls = t.get("calls", [])
        if self.path.endswith("/responses"):
            items = [{"type": "reasoning", "id": "rs_%d" % n, "summary": [], "encrypted_content": "sealed%d" % n}]
            if t.get("text"): items.append({"type": "message", "id": "msg_%d" % n, "role": "assistant", "phase": "commentary" if calls or "actions" in t else "final_answer", "content": [{"type": "output_text", "text": t["text"], "annotations": []}]})
            if "actions" in t: items.append({"type": "computer_call", "id": "cu_%d" % n, "call_id": "call_%d" % n, "status": "completed", "actions": t["actions"], "pending_safety_checks": t.get("checks", [])})
            for k, c in enumerate(calls): items.append({"type": "function_call", "id": "fc_%d_%d" % (n, k), "call_id": "call_%d_%d" % (n, k), "name": c["name"], "arguments": json.dumps(c["input"])})
            return self.out(200, json.dumps({"id": "resp_%d" % n, "status": t.get("state", "completed"), "output": items}))
        blocks = [{"type": "thinking", "thinking": t.get("note", ""), "signature": "sig"}]
        if t.get("text"): blocks.append({"type": "text", "text": t["text"]})
        for k, c in enumerate(calls):
            b = {"type": "tool_use", "id": "toolu_%d_%d" % (n, k), "name": c["name"], "input": c["input"]}
            if c["name"] not in OWN: b["toolset_name"] = "computer"
            blocks.append(b)
        self.out(200, json.dumps({"id": "msg_%d" % n, "type": "message", "role": "assistant", "content": blocks, "stop_reason": t.get("stop", "tool_use" if calls else "end_turn"), "usage": {"input_tokens": 1, "output_tokens": 1}}))
http.server.ThreadingHTTPServer(("127.0.0.1", 8099), H).serve_forever()
