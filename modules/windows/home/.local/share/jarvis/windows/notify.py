#!/usr/bin/env python3
"""notify-send for Windows: the forms the kit's scripts use.

  notify-send [-a APP] [-t MS] [-u low|normal|critical] [-p] [-r ID] [-h HINT] "Title" ["Body"]
  notify-send ... -A key=Label [-A key2=Label2] "Title" "Body"     waits; prints the key of the button chosen

Shown as a Windows notification (a toast, through Windows PowerShell). A notification with buttons is also written to
~/.local/state/jarvis/notify/<id>.json, the same place Jarvis for Mac uses, so it is on the "Needs you" list and can be
answered there (jarvis-needs act notify:<id> <key>) whatever happens to the toast. Every notification is also written
to ~/.local/state/jarvis/windows/notified.log. JARVIS_WIN_NO_TOAST=1 (the tests) shows nothing."""
import json
import os
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
D = HOME / ".local/state/jarvis/notify"
LOG = HOME / ".local/state/jarvis/windows/notified.log"
a = sys.argv[1:]
app = "Jarvis"; timeout = None; urgency = "normal"; actions = []; print_id = False; replace = 0; hints = []; pos = []
TAKES = {"-a": "app", "--app-name": "app", "-t": "t", "--expire-time": "t", "-u": "u", "--urgency": "u", "-A": "A",
         "--action": "A", "-r": "r", "--replace-id": "r", "-h": "h", "--hint": "h", "-i": "", "--icon": "",
         "-c": "", "--category": ""}
i = 0
while i < len(a):
    o = a[i]; i += 1
    val = None
    if o.startswith("--") and "=" in o and o.split("=", 1)[0] in TAKES:
        o, val = o.split("=", 1)
    if o in TAKES:
        if val is None:
            val = a[i] if i < len(a) else ""; i += 1
        k = TAKES[o]
        if k == "app": app = val
        elif k == "t": timeout = int(val) if val.lstrip("-").isdigit() else None
        elif k == "u": urgency = val
        elif k == "A":
            key, _, label = val.partition("="); actions.append({"key": key, "label": label or key})
        elif k == "r": replace = int(val) if val.isdigit() else 0
        elif k == "h": hints.append(val)
    elif o in ("-p", "--print-id"): print_id = True
    elif o in ("-w", "--wait", "-e", "--transient"): pass
    elif o == "--": pos += a[i:]; break
    else: pos.append(o)
title = pos[0] if pos else ""
body = pos[1] if len(pos) > 1 else ""

D.mkdir(parents=True, exist_ok=True)
LOG.parent.mkdir(parents=True, exist_ok=True)
nid = replace or (int(time.time() * 1000) % 800000 * 10 + os.getpid() % 10) % 8000000 + 1
if print_id:
    print(nid, flush=True)
payload = {"id": nid, "app": app, "title": title, "body": body, "urgency": urgency, "timeout": timeout,
           "actions": actions, "ts": int(time.time())}
with open(LOG, "a", encoding="utf-8") as f:
    f.write(json.dumps(payload, ensure_ascii=False) + "\n")

PS = r"""
$ErrorActionPreference = 'Stop'
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
$x = New-Object Windows.Data.Xml.Dom.XmlDocument
$x.LoadXml($env:JARVIS_TOAST_XML)
$t = [Windows.UI.Notifications.ToastNotification]::new($x)
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($env:JARVIS_TOAST_APP).Show($t)
"""
# Windows shows a toast only for an app it knows: Windows PowerShell's own id until Jarvis has a Start menu entry.
APP_ID = os.environ.get("JARVIS_TOAST_APP_ID", r"{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe")


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def show():
    """A Windows toast. Never raises."""
    if os.environ.get("JARVIS_WIN_NO_TOAST") or os.environ.get("JARVIS_NOTIFY_SHIM_DRY"):
        return
    extra = "  (answer it in Needs you: jarvis-needs)" if actions else ""
    scen = ' scenario="reminder"' if urgency == "critical" else ""
    xml = (f'<toast{scen}><visual><binding template="ToastGeneric"><text>{esc(title)}</text>'
           f'<text>{esc(body + extra)}</text></binding></visual></toast>')
    try:
        subprocess.run(["powershell.exe", "-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command", PS],
                       env=dict(os.environ, JARVIS_TOAST_XML=xml, JARVIS_TOAST_APP=APP_ID),
                       capture_output=True, timeout=20, creationflags=0x08000000)
    except Exception:
        pass


if not actions:
    show(); sys.exit(0)

# With buttons: stay until one is chosen (in Needs you, or with jarvis-needs act), or the time runs out.
f, res = D / f"{nid}.json", D / f"{nid}.result"
res.unlink(missing_ok=True)
wait = 6 * 3600 if timeout == 0 else (timeout / 1000 if timeout else 60)
payload["expires"] = int(time.time() + wait); payload["pid"] = os.getpid()
f.write_text(json.dumps(payload))
show()
deadline = time.time() + wait
key = ""
try:
    while time.time() < deadline:
        if res.exists():
            key = res.read_text().strip(); break
        time.sleep(0.25)
finally:
    f.unlink(missing_ok=True); res.unlink(missing_ok=True)
if key:
    print(key)
sys.exit(0)
