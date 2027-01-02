# a stand-in for Ollama / LM Studio on a spare port: lists one model and answers one message the Anthropic way
# (/v1/messages, what Claude Code speaks) or the OpenAI way (/v1/chat/completions, what jarvis-models run speaks).
# With a second argument, a file: every chat request is written there (who it said it was, and what it sent), and
# "<file>.mode" holding "fail" makes the chat answer with an error.
# A key it doesn't take: "refused-401" gets what most services answer, "refused-400" (or the shape of a Grok Build
# token) what xAI answers: 400, where only the words say it is the key. "broken-400" gets a 400 about something else.
import http.server, json, os, sys, threading
LOG = sys.argv[2] if len(sys.argv) > 2 else None
# LOCAL_SERVER_OLLAMA=1: also what `jarvis-kit setup-local` asks Ollama itself (its version, one timed answer) and
# the model that command makes, jarvis-local
OLLAMA = os.environ.get("LOCAL_SERVER_OLLAMA") == "1"
NAMES = ("tiny", "tiny:latest") + (("jarvis-local", "jarvis-local:latest") if OLLAMA else ())
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, body):
        raw = json.dumps(body).encode(); self.send_response(code); self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(raw))); self.end_headers(); self.wfile.write(raw)
    def refused(self):
        key = (self.headers.get("authorization") or "")[len("Bearer "):]
        if key.startswith(("refused-400", "grok_")):
            self.send(400, {"code": "invalid-argument", "error": "Incorrect API key provided. You can obtain an API key from https://console.example."})
        elif key.startswith("refused-401"): self.send(401, {"error": {"message": "Invalid API key"}})
        elif key.startswith("broken-400"): self.send(400, {"error": {"message": "That request can't be read"}})
        else: return False
        return True
    def do_GET(self):
        if self.refused(): return
        if OLLAMA and self.path == "/api/version": return self.send(200, {"version": "0.99.0"})
        if OLLAMA and self.path == "/v1/models": return self.send(200, {"data": [{"id": "tiny:latest"}, {"id": "jarvis-local:latest"}]})
        self.send(200, {"data": [{"id": "tiny:latest"}]}) if self.path == "/v1/models" else self.send(404, {"error": "not found"})
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("content-length") or 0)) or b"{}")
        if OLLAMA and self.path == "/api/generate":
            # LOCAL_SERVER_SLOW_FIRST=N: the first N timed answers come at 5 tokens a second (a model that doesn't fit)
            H.timed = getattr(H, "timed", 0) + 1
            if H.timed <= int(os.environ.get("LOCAL_SERVER_SLOW_FIRST") or 0):
                return self.send(200, {"response": "ok", "eval_count": 10, "eval_duration": 2000000000})
            return self.send(200, {"response": "ok", "eval_count": 50, "eval_duration": 2000000000})
        if self.path == "/v1/chat/completions":
            if LOG:
                with open(LOG, "a") as f: f.write(json.dumps({"auth": self.headers.get("authorization"), "body": body}) + "\n")
                if os.path.exists(LOG + ".mode") and open(LOG + ".mode").read().strip() == "fail":
                    return self.send(500, {"error": {"message": "the model crashed"}})
            if self.refused(): return
            if body.get("model") not in NAMES: return self.send(404, {"error": {"message": f"model '{body.get('model')}' not found"}})
            said = [m.get("content") for m in body.get("messages", []) if m.get("role") == "user"][-1]
            return self.send(200, {"choices": [{"message": {"role": "assistant", "content": "<think>let me see</think>\nlocal: " + str(said)[:80]}}],
                                   "usage": {"prompt_tokens": 9, "completion_tokens": 3}})
        if self.path != "/v1/messages": return self.send(404, {"error": "not found"})
        if body.get("model") not in (("tiny", "jarvis-local") if OLLAMA else ("tiny",)): return self.send(404, {"error": {"message": f"model '{body.get('model')}' not found"}})
        self.send(200, {"type": "message", "role": "assistant", "model": "tiny", "content": [{"type": "text", "text": "ok"}]})
s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
open(sys.argv[1], "w").write(str(s.server_address[1]))
threading.Timer(600, s.shutdown).start()   # never outlives the tests
s.serve_forever()
