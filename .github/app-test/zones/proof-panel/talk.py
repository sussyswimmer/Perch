# A stand-in for the service behind Claude Code, on this Mac only: what the prompt says decides the answer.
#   "stall": says nothing for a minute. "tool": asks to run a command, then says done. "break": an error. else: done.
import http.server, json, sys, time
def text_of(m):
    c = m.get("content"); return c if isinstance(c, str) else " ".join(b.get("text", "") for b in c if isinstance(b, dict) and b.get("type") == "text")
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def answer(self, code, body, kind="application/json"):
        b = body.encode(); self.send_response(code); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_HEAD(self): self.answer(200, "")
    def do_GET(self): self.answer(200, "{}")
    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        try: q = json.loads(raw)
        except Exception: q = {}
        if "count_tokens" in self.path: return self.answer(200, '{"input_tokens": 10}')
        if "/v1/messages" not in self.path: return self.answer(200, "{}")
        ms = q.get("messages") or [{}]; last = ms[-1]; said = " ".join(text_of(m) for m in ms if m.get("role") == "user")
        has_tools = any(t.get("name") == "Bash" for t in q.get("tools") or [])
        back = isinstance(last.get("content"), list) and any(b.get("type") == "tool_result" for b in last["content"])
        word = next((w for w in ("stall", "tool", "break") if "please " + w in said.split("please next")[-1]), "") if has_tools else ""
        with open(sys.argv[2], "a") as f: f.write("%s asked: %s back=%s tools=%s\n" % (time.strftime("%T"), word or "-", back, has_tools))
        if word == "break": return self.answer(400, '{"type":"error","error":{"type":"invalid_request_error","message":"made up"}}')
        if word == "stall": time.sleep(60)
        if back: time.sleep(5)
        use = word == "tool" and not back
        block = {"type": "tool_use", "id": "toolu_%d" % int(time.time()), "name": "Bash", "input": {}} if use else {"type": "text", "text": ""}
        delta = {"type": "input_json_delta", "partial_json": json.dumps({"command": "mkdir -p made-by-tool && sleep 3", "description": "Make a folder"})} if use else {"type": "text_delta", "text": "All done."}
        head = {"id": "msg_1", "type": "message", "role": "assistant", "model": q.get("model", "x"), "content": [], "stop_reason": None, "stop_sequence": None, "usage": {"input_tokens": 10, "output_tokens": 1}}
        if not q.get("stream"):
            head["content"] = [dict(block, input=json.loads(delta["partial_json"])) if use else {"type": "text", "text": "All done."}]; head["stop_reason"] = "tool_use" if use else "end_turn"; return self.answer(200, json.dumps(head))
        ev = [("message_start", {"message": head}), ("content_block_start", {"index": 0, "content_block": block}), ("content_block_delta", {"index": 0, "delta": delta}), ("content_block_stop", {"index": 0}),
              ("message_delta", {"delta": {"stop_reason": "tool_use" if use else "end_turn", "stop_sequence": None}, "usage": {"output_tokens": 5}}), ("message_stop", {})]
        self.answer(200, "".join("event: %s\ndata: %s\n\n" % (n, json.dumps(dict(d, type=n))) for n, d in ev), "text/event-stream")
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
