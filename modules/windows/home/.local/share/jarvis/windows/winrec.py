"""winrec.py: record the microphone to a WAV file on Windows (the pw-record stand-in calls it).

  python winrec.py FILE [--rate 16000] [--channels 1]

Records 16-bit PCM from the default microphone through Windows' own waveIn API (winmm, built into Windows: nothing to
install) until FILE.stop appears, Ctrl+C, or 2 minutes. The WAV header is rewritten after every 50 ms of sound, so
even if the process is killed the file holds everything up to then. FILE.stop is removed on the way out.

For the tests: JARVIS_WIN_FAKE_REC=<a wav file> stands in for the microphone: that file is copied to FILE, then it
waits for FILE.stop as a real recording would. The microphone is never opened."""
import ctypes
import os
import shutil
import signal
import struct
import sys
import time
from ctypes import wintypes
from pathlib import Path

MAX_SECS = 120
CHUNK_SECS = 0.05
NBUF = 8
stop_now = False


def on_signal(*_):
    global stop_now
    stop_now = True


def args(a):
    rate, ch, out = 16000, 1, None
    i = 0
    while i < len(a):
        if a[i] == "--rate":
            rate = int(a[i + 1]); i += 2
        elif a[i] == "--channels":
            ch = int(a[i + 1]); i += 2
        elif a[i].startswith("--"):
            i += 1
        else:
            out = a[i]; i += 1
    return rate, ch, out


def header(rate, ch, nbytes):
    return (b"RIFF" + struct.pack("<I", 36 + nbytes) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 1, ch, rate,
            rate * ch * 2, ch * 2, 16) + b"data" + struct.pack("<I", nbytes))


def wait_for_stop(stopf, until):
    while not stop_now and not stopf.exists() and time.time() < until:
        time.sleep(0.05)


def fake(src, out, stopf):
    shutil.copyfile(src, out)
    wait_for_stop(stopf, time.time() + MAX_SECS)
    return 0


def record(out, rate, ch, stopf):
    winmm = ctypes.WinDLL("winmm")

    class WAVEFORMATEX(ctypes.Structure):
        _fields_ = [("wFormatTag", wintypes.WORD), ("nChannels", wintypes.WORD), ("nSamplesPerSec", wintypes.DWORD),
                    ("nAvgBytesPerSec", wintypes.DWORD), ("nBlockAlign", wintypes.WORD),
                    ("wBitsPerSample", wintypes.WORD), ("cbSize", wintypes.WORD)]

    class WAVEHDR(ctypes.Structure):
        pass
    WAVEHDR._fields_ = [("lpData", ctypes.c_void_p), ("dwBufferLength", wintypes.DWORD),
                        ("dwBytesRecorded", wintypes.DWORD), ("dwUser", ctypes.c_size_t), ("dwFlags", wintypes.DWORD),
                        ("dwLoops", wintypes.DWORD), ("lpNext", ctypes.POINTER(WAVEHDR)), ("reserved", ctypes.c_size_t)]
    WHDR_DONE = 1
    fmt = WAVEFORMATEX(1, ch, rate, rate * ch * 2, ch * 2, 16, 0)
    hwi = wintypes.HANDLE()
    r = winmm.waveInOpen(ctypes.byref(hwi), 0xFFFFFFFF, ctypes.byref(fmt), 0, 0, 0)   # WAVE_MAPPER, no callback
    if r != 0:
        print(f"winrec: the microphone couldn't be opened (waveInOpen error {r}): is one plugged in, and is "
              "microphone access on in Settings > Privacy & security > Microphone?", file=sys.stderr)
        return 1
    size = int(rate * CHUNK_SECS) * ch * 2
    bufs = [ctypes.create_string_buffer(size) for _ in range(NBUF)]
    hdrs = [WAVEHDR() for _ in range(NBUF)]
    hs = ctypes.sizeof(WAVEHDR)
    for b, h in zip(bufs, hdrs):
        h.lpData = ctypes.cast(b, ctypes.c_void_p); h.dwBufferLength = size
        winmm.waveInPrepareHeader(hwi, ctypes.byref(h), hs)
        winmm.waveInAddBuffer(hwi, ctypes.byref(h), hs)
    total = 0
    with open(out, "wb") as f:
        f.write(header(rate, ch, 0))

        def take(h, b, again):
            nonlocal total
            n = h.dwBytesRecorded
            if n:
                f.write(b.raw[:n]); total += n
                f.seek(0); f.write(header(rate, ch, total)); f.seek(0, 2); f.flush()
            winmm.waveInUnprepareHeader(hwi, ctypes.byref(h), hs)
            if again:
                h.dwFlags = 0; h.dwBytesRecorded = 0
                winmm.waveInPrepareHeader(hwi, ctypes.byref(h), hs)
                winmm.waveInAddBuffer(hwi, ctypes.byref(h), hs)

        winmm.waveInStart(hwi)
        until = time.time() + MAX_SECS
        i = 0
        try:
            while not stop_now and not stopf.exists() and time.time() < until:
                h, b = hdrs[i], bufs[i]
                if h.dwFlags & WHDR_DONE:
                    take(h, b, True); i = (i + 1) % NBUF
                else:
                    time.sleep(0.01)
        finally:
            winmm.waveInStop(hwi); winmm.waveInReset(hwi)   # the reset hands back the buffers still out, marked done
            for k in range(NBUF):
                h, b = hdrs[(i + k) % NBUF], bufs[(i + k) % NBUF]
                take(h, b, False)
            winmm.waveInClose(hwi)
    return 0


def main(a):
    rate, ch, out = args(a)
    if not out or out == "-":
        print("winrec: give a file to record to", file=sys.stderr); return 2
    stopf = Path(out + ".stop")
    for s in ("SIGINT", "SIGTERM", "SIGBREAK"):
        if hasattr(signal, s):
            signal.signal(getattr(signal, s), on_signal)
    try:
        src = os.environ.get("JARVIS_WIN_FAKE_REC")
        return fake(src, out, stopf) if src else record(out, rate, ch, stopf)
    finally:
        try:
            stopf.unlink()
        except OSError:
            pass


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
