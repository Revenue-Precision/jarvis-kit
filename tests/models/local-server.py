# a stand-in for Ollama / LM Studio on a spare port: lists one model and answers one message the Anthropic way
import http.server, json, sys, threading
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, body):
        raw = json.dumps(body).encode(); self.send_response(code); self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(raw))); self.end_headers(); self.wfile.write(raw)
    def do_GET(self):
        self.send(200, {"data": [{"id": "tiny:latest"}]}) if self.path == "/v1/models" else self.send(404, {"error": "not found"})
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("content-length") or 0)) or b"{}")
        if self.path != "/v1/messages": return self.send(404, {"error": "not found"})
        if body.get("model") != "tiny": return self.send(404, {"error": {"message": f"model '{body.get('model')}' not found"}})
        self.send(200, {"type": "message", "role": "assistant", "model": "tiny", "content": [{"type": "text", "text": "ok"}]})
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
open(sys.argv[1], "w").write(str(s.server_address[1]))
threading.Timer(600, s.shutdown).start()   # never outlives the tests
s.serve_forever()
