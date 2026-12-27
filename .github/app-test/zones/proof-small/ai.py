# Temporary: a service on this Mac that always moves the pointer a little, and notes how much it was sent.
import http.server, json, os
OUT = os.environ["OUT"]; state = {"n": 0, "sum": 0}
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def do_POST(self):
        size = int(self.headers["Content-Length"]); left = size
        while left > 0: left -= len(self.rfile.read(min(left, 1 << 20)))
        state["n"] += 1; state["sum"] += size; n = state["n"]
        open(OUT + "/asked.txt", "a").write("%d %d KB, %d MB in all\n" % (n, size // 1024, state["sum"] >> 20))
        body = json.dumps({"id": "msg_%d" % n, "type": "message", "role": "assistant", "content": [{"type": "thinking", "thinking": "", "signature": "sig"}, {"type": "tool_use", "id": "toolu_%d" % n, "name": "mouse_move", "toolset_name": "computer", "input": {"coordinate": [600 + n % 60, 400]}}], "stop_reason": "tool_use", "usage": {"input_tokens": 1, "output_tokens": 1}}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
class S(http.server.ThreadingHTTPServer):
    address_family = 30 if os.uname().sysname == "Darwin" else 10
    def server_bind(self):
        import socket; self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0); super().server_bind()
S(("::", 8099), H).serve_forever()
