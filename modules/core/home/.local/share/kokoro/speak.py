import os, re, sys
from kokoro_onnx import Kokoro

# speak.py <voice> <text>: raw 24 kHz float32 samples on stdout, written sentence by sentence as each is ready, so
# the first words play after about one sentence of work instead of after the whole reply. SPEED env: 1.0 is normal.

def clean(t):
    """Make written text speakable: no markdown, links, file paths read letter by letter, or emoji."""
    t = re.sub(r"```.*?```", " ", t, flags=re.S)                 # code blocks are never read out
    t = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", t)               # [label](url) -> label
    t = re.sub(r"https?://\S+", "a link", t)
    t = re.sub(r"[`*_#>|~]+", "", t)                             # markdown marks
    t = re.sub(r"^\s*[-•]\s+", "", t, flags=re.M)                # bullets
    t = re.sub(r"[\U0001F000-\U0001FAFF☀-➿️]", "", t)   # emoji and symbols
    t = t.replace("&", " and ").replace("→", ", ").replace("—", ", ").replace("…", "...")
    return re.sub(r"\s+", " ", t).strip()

def sentences(t):
    """Split at . ! ? and line ends, keeping tiny pieces ("Ok.", "Hi.") joined to the next so the voice stays smooth."""
    parts = re.split(r"(?<=[.!?])\s+(?=[A-Z0-9\"'(])", t)
    out, cur = [], ""
    for p in parts:
        cur = f"{cur} {p}".strip()
        if len(cur) >= 25:
            out.append(cur); cur = ""
    if cur:
        if out and len(cur) < 25: out[-1] += " " + cur
        else: out.append(cur)
    return out

def main():
    d = os.path.expanduser("~/.local/share/kokoro")
    k = Kokoro(f"{d}/kokoro-v1.0.onnx", f"{d}/voices-v1.0.bin")
    voice, text = sys.argv[1], clean(sys.argv[2])
    lang = "en-gb" if voice.startswith("b") else "en-us"
    speed = float(os.environ.get("SPEED", "1.0"))
    out = sys.stdout.buffer
    for s in sentences(text):
        samples, _ = k.create(s, voice=voice, speed=speed, lang=lang)
        out.write(samples.astype("float32").tobytes()); out.flush()

main()
