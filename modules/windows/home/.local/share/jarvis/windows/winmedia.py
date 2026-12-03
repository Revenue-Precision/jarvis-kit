"""winmedia.py: the two things the meeting guard (jarvis-meetings) asks of Windows.

  python winmedia.py mic        the apps using the microphone right now, one per line (Windows' privacy records:
                                an app that started using it and hasn't stopped); Jarvis's own listeners left out
  python winmedia.py players    the media players Windows knows (Spotify, a browser tab, ...): app<TAB>status
  python winmedia.py pause      pause every player that is playing (one that is paused stays paused: never "play");
                                prints the ones it paused
  python winmedia.py playpause|next|previous   the media keys, for the player Windows has in front

For the tests: JARVIS_WIN_FAKE_MIC="Zoom,Discord" stands in for the microphone records, and JARVIS_WIN_NO_MEDIA=1 makes
`pause` and the media keys touch no player (what was asked goes to ~/.local/state/jarvis/windows/media.log instead)."""
import base64
import os
import subprocess
import sys
import time
from pathlib import Path

OURS = ("python", "pythonw", "jarvis", "superwhisper", "whisper", "voice-command", "bash", "mintty")
MIC = r"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone"
LOG = Path(os.environ.get("HOME") or Path.home()) / ".local/state/jarvis/windows/media.log"


def mic_apps():
    fake = os.environ.get("JARVIS_WIN_FAKE_MIC")
    out = [a.strip() for a in fake.split(",") if a.strip()] if fake is not None else scan_all()
    return [a for a in dict.fromkeys(out) if not any(o in a.lower() for o in OURS)]


def scan_all():
    import winreg
    out = []

    def scan(path, nonpackaged):
        try:
            k = winreg.OpenKey(winreg.HKEY_CURRENT_USER, path)
        except OSError:
            return
        with k:
            i = 0
            while True:
                try:
                    name = winreg.EnumKey(k, i)
                except OSError:
                    break
                i += 1
                if name == "NonPackaged":
                    continue
                try:
                    with winreg.OpenKey(k, name) as app:
                        start = winreg.QueryValueEx(app, "LastUsedTimeStart")[0]
                        stop = winreg.QueryValueEx(app, "LastUsedTimeStop")[0]
                except OSError:
                    continue
                if start and not stop:   # started, never stopped: using it now
                    label = name.split("#")[-1] if nonpackaged else name.split("_")[0].split(".")[-1]
                    out.append(label.removesuffix(".exe").removesuffix(".EXE"))

    scan(MIC, False)
    scan(MIC + r"\NonPackaged", True)
    return out


PS = r"""
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and
  $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, [Type]$t) { $task = $asTask.MakeGenericMethod($t).Invoke($null, @($op)); [void]$task.Wait(-1); $task.Result }
$M = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType=WindowsRuntime]
$m = Await ($M::RequestAsync()) $M
if ('@WHAT@' -in 'playpause','next','previous') {
  $c = $m.GetCurrentSession(); if (-not $c) { exit 1 }
  $op = switch ('@WHAT@') { 'playpause' { $c.TryTogglePlayPauseAsync() } 'next' { $c.TrySkipNextAsync() } 'previous' { $c.TrySkipPreviousAsync() } }
  [void](Await $op ([bool])); $c.SourceAppUserModelId; exit 0
}
foreach ($s in $m.GetSessions()) {
  $st = $s.GetPlaybackInfo().PlaybackStatus
  if ('@WHAT@' -eq 'pause') { if ("$st" -eq 'Playing') { [void](Await ($s.TryPauseAsync()) ([bool])); $s.SourceAppUserModelId } }
  else { "$($s.SourceAppUserModelId)`t$st" }
}
"""


def media(what):
    if what != "players" and os.environ.get("JARVIS_WIN_NO_MEDIA"):
        LOG.parent.mkdir(parents=True, exist_ok=True)
        with open(LOG, "a", encoding="utf-8") as f:
            f.write(time.strftime("%Y-%m-%d %H:%M:%S") + "\t" + what + "\n")
        return 0
    enc = base64.b64encode(PS.replace("@WHAT@", what).encode("utf-16-le")).decode()
    try:
        r = subprocess.run(["powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", enc],
                           capture_output=True, text=True, encoding="oem", errors="replace", timeout=20,
                           creationflags=0x08000000)
    except Exception as e:
        print(f"winmedia: {e}", file=sys.stderr); return 1
    sys.stdout.write(r.stdout)
    return r.returncode


def main(a):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if a[:1] == ["mic"]:
        for x in mic_apps():
            print(x)
        return 0
    if a[:1] in (["players"], ["pause"], ["playpause"], ["next"], ["previous"]):
        return media(a[0])
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
