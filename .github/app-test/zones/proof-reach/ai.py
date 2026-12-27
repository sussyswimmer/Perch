# Temporary: answers in place of the AI service, so the launcher can be tested without a key.
import http.server, json, socket, ssl, sys, threading, time
cert, key, LOG, OUT = sys.argv[1:5]
def log(*a):
    with open(LOG, "a") as f: f.write("%.2f %s\n" % (time.time() % 1000, " ".join(map(str, a))))
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def ev(self, d): self.wfile.write(("event: %s\ndata: %s\n\n" % (d["type"], json.dumps(d))).encode()); self.wfile.flush()
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        first = body["messages"][0]["content"]; last = body["messages"][-1]["content"]
        back = [b.get("content") for b in last if b.get("type") == "tool_result"] if isinstance(last, list) else None
        log("request", repr(first), "messages", len(body["messages"]), "tools", len(body.get("tools", [])), "results", back)
        self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.end_headers()
        try: self.answer(first, back)
        except OSError as e: log("the app went away", first, type(e).__name__)
    def answer(self, first, back):
        self.ev({"type": "message_start", "message": {"id": "m", "type": "message", "role": "assistant", "model": "claude-opus-5-5", "content": []}})
        def text(i, pieces, wait):
            self.ev({"type": "content_block_start", "index": i, "content_block": {"type": "text", "text": ""}})
            for p in pieces: self.ev({"type": "content_block_delta", "index": i, "delta": {"type": "text_delta", "text": p}}); time.sleep(wait)
            self.ev({"type": "content_block_stop", "index": i})
        calls = []
        def sh(n, before=""): return {"script": before + 'do shell script "echo %d >> %s/%s.txt"' % (n, OUT, first), "why": "Step %d" % n}
        if back is None:
            if first in ("five", "asks"): calls = [sh(n) for n in range(1, 6)]
            if first == "slowfirst": calls = [sh(1), {"script": "delay 30", "why": "Wait"}] + [sh(n) for n in range(2, 6)]
            if first.startswith("begin"): calls = [sh(n, "delay 0.3\n") for n in range(1, 6)]
        if first == "stream": text(0, ["word%d " % i for i in range(40)], .25)
        elif calls: text(0, ["Working on it. "], 0)
        else: text(0, ["Two and ", "two ", "are ", "four."] if back is None else ["All ", "done."], .3)
        for i, c in enumerate(calls, 1):
            self.ev({"type": "content_block_start", "index": i, "content_block": {"type": "tool_use", "id": "t%d" % i, "name": "run_applescript", "input": {}}})
            self.ev({"type": "content_block_delta", "index": i, "delta": {"type": "input_json_delta", "partial_json": json.dumps(c)}})
            self.ev({"type": "content_block_stop", "index": i})
        self.ev({"type": "message_delta", "delta": {"stop_reason": "tool_use" if calls else "end_turn"}, "usage": {"output_tokens": 9}})
        self.ev({"type": "message_stop"}); log("answered", first, "calls", len(calls))
# Name lookups for the stand-in: its address, and nothing for every other kind of record.
def names():
    u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.bind(("127.0.0.1", 5354))
    while True:
        q, who = u.recvfrom(2048); end = q.index(b"\0", 12) + 5; kind = int.from_bytes(q[end - 4:end - 2], "big"); a = kind == 1
        u.sendto(q[:2] + b"\x81\x80\0\1" + (b"\0\1" if a else b"\0\0") + b"\0\0\0\0" + q[12:end] + (b"\xc0\x0c\0\1\0\1\0\0\0\x05\0\4\x7f\0\0\1" if a else b""), who); log("lookup kind", kind)
threading.Thread(target=names, daemon=True).start()
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(cert, key)
class S(http.server.ThreadingHTTPServer):
    daemon_threads = True
    def finish_request(self, request, who):
        try: request.settimeout(20); t = c.wrap_socket(request, server_side=True)
        except OSError as e: log("handshake failed", e); return
        t.settimeout(None); self.RequestHandlerClass(t, who, self)
        try: t.close()
        except OSError: pass
s = S(("127.0.0.1", 443), H)
log("ready"); s.serve_forever()
