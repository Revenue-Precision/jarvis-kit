"""Jarvis hand gestures — webcam, fully local (MediaPipe on CPU, no tokens, nothing leaves the laptop).

  ✋ open palm (hold)   → play / pause
  👉 swipe right/left  → next / previous track   (move an open hand across ~a third of the frame)
  ✌️ (hold) next  ·  🤟 (hold) previous   (backup for swipes)
  👍 / 👎 (hold)        → volume up / down
  ☝️ point up (hold)   → Jarvis listens (same as saying "Hey Jarvis")

Pause:  touch ~/.config/jarvis/gestures-paused   (voice: "gestures off" / "gestures on")
"""
import os, subprocess, sys, time
from collections import deque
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
    import cv2
    import mediapipe as mp
except ImportError as e:
    wait_for_setup("Hand gestures", "setup-gestures", "import cv2, mediapipe", e)

HOME = Path.home()
HERE = Path(__file__).parent
PAUSE = HOME / ".config/jarvis/gestures-paused"
WAKE_TRIGGER = HOME / ".local/state/jarvis/wake-trigger"
FPS = 6            # idle rate; jumps to FAST_FPS while a hand is in view (catches swipes)
FAST_FPS = 20
HOLD = 0.5          # seconds a pose must be held
COOLDOWN = 1.2      # seconds between actions

def log(*a): print(time.strftime("%H:%M:%S"), *a, flush=True)

def osd(text):
    # every gesture that does something shows an osd: count it for jarvis-stats
    try:
        with open(HOME / ".local/state/jarvis/events.tsv", "a") as f:
            f.write(f"{int(time.time())}\tgesture\t{text}\n")
    except Exception:
        pass
    subprocess.Popen(["notify-send", "-a", "Jarvis", "-t", "900", "-h", "string:x-canonical-private-synchronous:gesture", text],
                     stderr=subprocess.DEVNULL)

def run(*cmd): subprocess.Popen(list(cmd), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

ACTIONS = {
    "Open_Palm":   ("⏯", lambda: run(str(HOME / ".local/bin/say-stop")) if subprocess.run(["pgrep", "-f", f"^{HOME}/.local/share/kokoro/venv/bin/python"], capture_output=True).returncode == 0
                              else run("omarchy-shell", "media", "playPause")),
    "Thumb_Up":    ("🔊 +10%", lambda: run("wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "10%+")),
    "Thumb_Down":  ("🔉 −10%", lambda: run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "10%-")),
    "Victory":     ("⏭ Next", lambda: run("omarchy-shell", "media", "next")),
    "ILoveYou":    ("⏮ Previous", lambda: run("omarchy-shell", "media", "previous")),
    "Pointing_Up": ("☝ Listening…", lambda: (WAKE_TRIGGER.parent.mkdir(parents=True, exist_ok=True), WAKE_TRIGGER.touch())),
}

def main():
    opts = mp.tasks.vision.GestureRecognizerOptions(
        base_options=mp.tasks.BaseOptions(model_asset_path=str(HERE / "gesture_recognizer.task")),
        running_mode=mp.tasks.vision.RunningMode.VIDEO, num_hands=1,
        min_hand_detection_confidence=0.5, min_tracking_confidence=0.4)
    rec = mp.tasks.vision.GestureRecognizer.create_from_options(opts)
    cam = None
    held, held_since, last_action = None, 0.0, 0.0
    track = deque()   # (t, wrist_x) for swipes
    t0 = time.monotonic()
    while True:
        if PAUSE.exists():
            if cam is not None: cam.release(); cam = None; log("paused (camera off)")
            time.sleep(1); continue
        if cam is None:
            cam = cv2.VideoCapture(0, cv2.CAP_V4L2) if sys.platform.startswith("linux") else cv2.VideoCapture(0)   # macOS: AVFoundation
            cam.set(cv2.CAP_PROP_FRAME_WIDTH, 640); cam.set(cv2.CAP_PROP_FRAME_HEIGHT, 360)
            if not cam.isOpened(): log("camera unavailable, retrying"); cam = None; time.sleep(5); continue
            log("watching for gestures")
        start = time.monotonic()
        ok, frame = cam.read()
        if not ok: cam.release(); cam = None; time.sleep(2); continue
        img = mp.Image(image_format=mp.ImageFormat.SRGB, data=cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
        res = rec.recognize_for_video(img, int((start - t0) * 1000))
        now = time.monotonic()
        name = res.gestures[0][0].category_name if res.gestures and res.gestures[0][0].score > 0.6 else None

        # swipe: an open hand travelling far horizontally within 0.6 s
        if res.hand_landmarks and name in ("Open_Palm", "None", None):
            x = res.hand_landmarks[0][0].x   # wrist, 0..1 in the (unmirrored) camera image
            track.append((now, x))
            while track and now - track[0][0] > 0.9: track.popleft()
            dx = track[-1][1] - track[0][1]
            if abs(dx) > 0.12 and len(track) > 2 and now - last_action > COOLDOWN: log(f"moving dx={dx:+.2f} n={len(track)}")
            if abs(dx) > 0.22 and now - last_action > COOLDOWN:
                # camera image is not mirrored: your hand moving to YOUR right moves left in the image
                if dx < 0: osd("⏭ Next"); run("omarchy-shell", "media", "next")
                else:      osd("⏮ Previous"); run("omarchy-shell", "media", "previous")
                log("swipe", "next" if dx < 0 else "previous")
                last_action = now; track.clear(); held = None
        else:
            track.clear()

        # held poses
        if name in ACTIONS:
            if name != held: held, held_since = name, now
            elif now - held_since >= HOLD and now - last_action > COOLDOWN and (len(track) < 2 or max(abs(p[1] - track[-1][1]) for p in track) < 0.06):   # hand held still
                label, fn = ACTIONS[name]; osd(label); fn(); log("pose", name)
                last_action = now; held = None
        else:
            held = None

        rate = FAST_FPS if res.hand_landmarks else FPS
        time.sleep(max(0, 1 / rate - (time.monotonic() - start)))

if __name__ == "__main__":
    main()
