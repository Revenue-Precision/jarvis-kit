"""Jarvis wake word: say "Hey Jarvis", then your command.

Runs fully locally (openWakeWord, CPU, no tokens). On detection it plays a
chime and keeps recording in one continuous take until you pause (~0.9 s),
then hands that recording to voice-command
(Superwhisper -> Claude -> the voice replies).

Pause: touch ~/.config/jarvis/wake-paused   Tune: JARVIS_WAKE_THRESHOLD (default 0.5)
"""
import os, subprocess, sys, time
from pathlib import Path

def wait_for_setup(what, cmd, check, err):
    """Its packages aren't in the venv (a setup that stopped half-way): say so once and wait, instead of crashing and
    being restarted every few seconds (Restart=always, KeepAlive) with the same traceback filling the log. Starts
    itself again once the setup has installed them."""
    msg = f"{what} can't start: {err}. Run: jarvis-kit {cmd} (or switch it off)"
    print(time.strftime("%H:%M:%S"), msg, flush=True)
    try:
        subprocess.Popen([str(Path.home() / ".local/bin/jarvis-notify"), "--source", f"jarvis-{cmd[6:]}", "--level", "warn",
                          "--title", "Not set up yet", msg], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        pass
    while True:
        time.sleep(300)
        if subprocess.run([sys.executable, "-c", check], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
            os.execv(sys.executable, [sys.executable] + sys.argv)

try:
    import numpy as np
    from openwakeword.model import Model
except ImportError as e:
    wait_for_setup("The wake word", "setup-wake", "import numpy, openwakeword.model", e)

HOME = Path.home()
MODELS = Path(__import__("openwakeword").__file__).parent / "resources/models"
VC = str(HOME / ".local/bin/voice-command")
HUD = str(HOME / ".local/bin/jarvis-hud")
def hud(*a): subprocess.Popen([HUD, *a], stderr=subprocess.DEVNULL)
SAY = str(HOME / ".local/bin/say")
PAUSE = HOME / ".config/jarvis/wake-paused"
TRIGGER = HOME / ".local/state/jarvis/wake-trigger"   # touched by gestures (point up) to start listening
THRESH = float(os.environ.get("JARVIS_WAKE_THRESHOLD", "0.5"))
RATE, CHUNK = 16000, 1280  # 80 ms frames, what openWakeWord expects

def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)

def mic():
    # pw-record follows the default mic (now the USB mic), raw 16-bit mono
    return subprocess.Popen(["pw-record", "--rate", str(RATE), "--channels", "1", "--format", "s16", "-"],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0)

def frames(proc):
    need = CHUNK * 2
    while True:
        buf = b""
        while len(buf) < need:
            b = proc.stdout.read(need - len(buf))
            if not b:
                return
            buf += b
        yield np.frombuffer(buf, dtype=np.int16)

def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean((x.astype(np.float32) / 32768) ** 2)) + 1e-9)

def save_wav(path, pcm):
    import wave
    w = wave.open(str(path), "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes(pcm.astype(np.int16).tobytes()); w.close()

CHIME = str(Path(__file__).parent / "chime.wav")
OUT = HOME / ".local/state/voice-command/wake.wav"

def main():
    from collections import deque
    model = Model(wakeword_model_paths=[str(MODELS / "hey_jarvis_v0.1.onnx")])
    log(f"listening for 'hey jarvis' (threshold {THRESH})")
    while True:
        proc = mic()
        noise = -50.0
        ring = deque(maxlen=6)          # last ~0.5 s, in case the command started mid-"jarvis"
        cooldown_until = 0.0
        try:
            for f in frames(proc):
                db = rms_db(f)
                noise = 0.98 * noise + 0.02 * min(db, noise + 3)   # slow-moving background level
                ring.append(f)
                if PAUSE.exists():
                    continue
                score = max(model.predict(f).values())
                if TRIGGER.exists():
                    TRIGGER.unlink(missing_ok=True); score = 1.0; ring.clear()   # gesture / follow-up question: listen now
                    subprocess.Popen(["notify-send", "-a", "Jarvis", "-t", "4000", "🎙 Listening for your answer…"], stderr=subprocess.DEVNULL)
                if score < THRESH or time.time() < cooldown_until:
                    continue
                if subprocess.run(["pgrep", "-f", f"^{HOME}/.local/share/kokoro/venv/bin/python"], capture_output=True).returncode == 0:
                    # Jarvis is talking: only a clear "Hey Jarvis" interrupts (barge-in), so it never wakes on its own voice
                    if score < 0.6:
                        model.reset(); continue
                    subprocess.run([str(HOME / ".local/bin/say-stop")])
                    log("barge-in: stopped speech")
                log(f"wake ({score:.2f})")
                hud("listening")
                model.reset()
                # One continuous take: keep the audio that's already flowing, stop at a pause.
                take = list(ring); start = time.time(); last_voice = time.time(); spoke = False
                for g in frames(proc):
                    take.append(g)
                    t = time.time() - start
                    if t > 0.35 and rms_db(g) > noise + 10:   # ignore the chime itself
                        last_voice = time.time(); spoke = True
                    quiet = time.time() - last_voice
                    if (spoke and quiet > 0.9) or (not spoke and t > 4) or t > 12:
                        break
                # If the command was said in one breath ("hey jarvis open spotify"), the ring
                # already holds its start, so treat that as speech too.
                if not spoke and max(rms_db(x) for x in take[:8]) > noise + 10:
                    spoke = True
                if spoke:
                    OUT.parent.mkdir(parents=True, exist_ok=True)
                    save_wav(OUT, np.concatenate(take))
                    log(f"command captured ({len(take) * CHUNK / RATE:.1f}s)")
                    hud("thinking", "…")
                    subprocess.Popen(["systemd-run", "--user", "--scope", "--collect", "-q", VC, "file", str(OUT)])  # own scope: apps it launches survive a jarvis-wake restart
                else:
                    log("nothing said"); hud("idle")
                cooldown_until = time.time() + 2
                ring.clear()
        except Exception as e:
            log("error:", e)
        finally:
            proc.kill()
        time.sleep(2)  # mic vanished (unplugged?) — retry

if __name__ == "__main__":
    main()
