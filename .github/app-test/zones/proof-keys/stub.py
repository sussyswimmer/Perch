# Temporary: the made-up AI service of the test Mac. Everything is written to events.jsonl.txt with its time.
import http.server, json, os, sys, threading, time
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import answers
OUT = os.environ["OUT"]; LOG = open(OUT + "/events.jsonl.txt", "a", buffering=1); lock = threading.RLock(); S = {"n": 0}
def note(kind, **more):
    with lock: LOG.write(json.dumps({"t": round(time.time(), 3), "kind": kind, **more}, ensure_ascii=False) + "\n")
def words(body):
    last = (body.get("messages") or [{}])[-1].get("content", ""); last = last if isinstance(last, list) else [{"text": last}]
    return " ".join(c["text"] for c in last if isinstance(c.get("text"), str))
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path.startswith("/hit"): note("hit", path=self.path)
        b = str(S["n"]).encode(); self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
        with lock: S["n"] += 1; n = S["n"]
        said = (words(body).split() or [""])[-1]; note("ask", n=n, said=said, key=(self.headers.get("x-api-key") or "")[-8:], stream=bool(body.get("stream")), messages=len(body.get("messages") or []))
        pieces, wait = answers.answer(said); sent = 0
        with open(OUT + "/answer-%s.txt" % said[:20].replace("/", ""), "w", encoding="utf-8") as f: f.write("".join(pieces))
        try:
            self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.end_headers()
            self.ev({"type": "message_start", "message": {"id": "m%d" % n, "type": "message", "role": "assistant", "model": "claude-opus-5-5", "content": []}}); time.sleep(.6)
            self.ev({"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}); begun = time.time(); note("first words", n=n, said=said)
            for p in pieces: self.ev({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": p}}); sent += 1; time.sleep(max(0, begun + sent * wait - time.time()))
            note("last words", n=n, said=said, pieces=sent)
            self.ev({"type": "content_block_stop", "index": 0}); self.ev({"type": "message_delta", "delta": {"stop_reason": "end_turn"}, "usage": {"output_tokens": 9}}); self.ev({"type": "message_stop"}); note("stream over", n=n, said=said, pieces=sent)
        except OSError: note("hung up", n=n, said=said, pieces=sent)
    def ev(self, d): self.wfile.write(("event: %s\ndata: %s\n\n" % (d["type"], json.dumps(d))).encode()); self.wfile.flush()
http.server.ThreadingHTTPServer.daemon_threads = True
note("ready"); http.server.ThreadingHTTPServer(("127.0.0.1", 8099), H).serve_forever()
