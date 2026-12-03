"""winplay.py RATE: play raw mono 32-bit float samples from stdin (what Kokoro's speak.py writes) on Windows.

Turns them into a 16-bit WAV in memory and plays it with winsound (Python's own, nothing to install); it returns when
the sound has played. JARVIS_WIN_SILENT=1 (the tests): nothing is heard, the WAV goes to
~/.local/state/jarvis/windows/last-said.wav instead."""
import array
import io
import os
import sys
import wave
from pathlib import Path


def main(a):
    rate = int(a[0]) if a else 24000
    data = sys.stdin.buffer.read()
    f = array.array("f"); f.frombytes(data[:len(data) - len(data) % 4])
    if not f:
        return 0
    pcm = array.array("h", (max(-32767, min(32767, int(x * 32767))) for x in f))
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate); w.writeframes(pcm.tobytes())
    if os.environ.get("JARVIS_WIN_SILENT"):
        out = Path(os.environ.get("HOME") or Path.home()) / ".local/state/jarvis/windows/last-said.wav"
        out.parent.mkdir(parents=True, exist_ok=True); out.write_bytes(buf.getvalue())
        return 0
    import winsound
    winsound.PlaySound(buf.getvalue(), winsound.SND_MEMORY)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
