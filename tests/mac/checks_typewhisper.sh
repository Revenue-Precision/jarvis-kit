# shellcheck shell=bash disable=SC2154
# Sourced by tests/mac.sh: the talk key through the TypeWhisper app's local API (a small server stands in for the app).
echo "TypeWhisper"
TWD="$H/Library/Application Support/TypeWhisper"; mkdir -p "$TWD" "$T/tw"
cat > "$T/tw/server.py" <<'PY'
import http.server, json, pathlib, sys
d, info = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
class S(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        with open(d / "asked.log", "a") as f:
            f.write(f"{self.path} {self.headers.get('Authorization')} wav={b'RIFF' in body} pt={b'name=' in body and b'language' in body}\n")
        ok = self.headers.get("Authorization") == "Bearer tok-1" and not (d / "broken").exists()
        out = json.dumps({"text": (d / "says").read_text()} if ok else {"error": {"message": "no"}}).encode()
        self.send_response(200 if ok else 503); self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)
    def log_message(self, *a): pass
srv = http.server.HTTPServer(("127.0.0.1", 0), S)
info.write_text(json.dumps({"port": srv.server_port, "token": "tok-1"}))
srv.serve_forever()
PY
printf ' Open the\ncalendar. ' > "$T/tw/says"
python3 -I "$T/tw/server.py" "$T/tw" "$TWD/api-discovery.json" & TWPID=$!
waitfor "[ -s '$TWD/api-discovery.json' ]"
twhear() { : > "$FAKE_STATE/whisper.log"; M env "$@" bash -c 'WAV=$1; STATE=$2; LOG=$2/log; NOTIFY_ID_FILE=$2/id; . "$3"; transcribe' _ "$T/tw/cmd.wav" "$T/tw" "$KIT/modules/mac/home/.local/share/jarvis/mac/voice.sh"; }   # the kit's own: the installed one is gone by now (uninstall was checked before this)
mkdir -p "$H/.local/share/jarvis/whisper"; [ -s "$H/.local/share/jarvis/whisper/ggml-base.bin" ] || echo model > "$H/.local/share/jarvis/whisper/ggml-base.bin"
printf 'RIFF' > "$T/tw/cmd.wav"
check "TypeWhisper's API is on: it turns the speech into text, whisper.cpp isn't asked" "[ \"\$(twhear A=1)\" = 'Open the calendar.' ] && [ ! -s '$FAKE_STATE/whisper.log' ] && grep -q '^/v1/transcribe Bearer tok-1 wav=True pt=False' '$T/tw/asked.log'"
check "...with the language you set" "twhear JARVIS_STT_LANG=pt && tail -1 '$T/tw/asked.log' | grep -q 'pt=True'"
check "JARVIS_STT=whisper: TypeWhisper is left alone" "n=\$(wc -l < '$T/tw/asked.log'); [ \"\$(twhear JARVIS_STT=whisper)\" = 'Open Safari.' ] && [ \"\$(wc -l < '$T/tw/asked.log')\" = \"\$n\" ]"
: > "$T/tw/says"
check "it heard no words: nothing is made up, and whisper.cpp isn't asked again" "! twhear JARVIS_STT=typewhisper && [ ! -s '$FAKE_STATE/whisper.log' ]"
touch "$T/tw/broken"
check "it can't answer (no model yet): whisper.cpp takes over" "[ \"\$(twhear JARVIS_STT=typewhisper)\" = 'Open Safari.' ] && grep -q \"TypeWhisper didn't answer\" '$T/tw/log'"
kill "$TWPID" 2>/dev/null; wait "$TWPID" 2>/dev/null; rm -rf "${TWD:?}"
check "jarvis-kit setup-typewhisper --dry-run: the app, its API with a token, and Jarvis set to use it; nothing is done" "M '$KIT/bin/jarvis-kit' setup-typewhisper --dry-run > '$T/tw/dry.log' 2>&1; grep -q 'brew install --cask typewhisper/tap/typewhisper' '$T/tw/dry.log' && [ \"\$(grep -n 'apiServerRequiresAuthentication' '$T/tw/dry.log' | cut -d: -f1)\" -lt \"\$(grep -n 'apiServerEnabled' '$T/tw/dry.log' | cut -d: -f1)\" ] && ! grep -q JARVIS_STT= '$H/.config/jarvis/kit.env'"
