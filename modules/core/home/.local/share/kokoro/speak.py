import sys, os
from kokoro_onnx import Kokoro
d = os.path.expanduser("~/.local/share/kokoro")
k = Kokoro(f"{d}/kokoro-v1.0.onnx", f"{d}/voices-v1.0.bin")
voice, text = sys.argv[1], sys.argv[2]
lang = "en-gb" if voice.startswith("b") else "en-us"
samples, sr = k.create(text, voice=voice, speed=float(os.environ.get("SPEED", "1.0")), lang=lang)
sys.stdout.buffer.write(samples.astype("float32").tobytes())
