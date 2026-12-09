"""winstt.py: speech to text with Windows' own speech recognition, the fallback when whisper.cpp isn't set up.

  python winstt.py FILE.wav     prints what was said (exit 0; empty when nothing was heard)
                                exit 3 when this Windows has no speech recognizer for dictation

Uses System.Speech (built into Windows, offline) with its dictation grammar, reading the recorded file: it never opens
the microphone. Its English is much weaker than whisper.cpp's and it depends on the speech languages installed in
Settings > Time & language > Speech; jarvis-kit setup-stt is the better path.

For the tests: JARVIS_WIN_FAKE_STT=<text> is printed instead (exit 3 when it is empty: "no recognizer")."""
import base64
import os
import subprocess
import sys

PS = r"""
Add-Type -AssemblyName System.Speech
$r = [System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers() | Select-Object -First 1
if (-not $r) { exit 3 }
$e = New-Object System.Speech.Recognition.SpeechRecognitionEngine($r)
$e.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
$e.SetInputToWaveFile($env:JARVIS_STT_WAV)
$words = @()
while ($true) { $res = $e.Recognize(); if (-not $res) { break }; $words += $res.Text }
$e.Dispose()
[Console]::OutputEncoding = [Text.Encoding]::UTF8
($words -join ' ')
"""


def main(a):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if len(a) != 1:
        print(__doc__, file=sys.stderr); return 2
    fake = os.environ.get("JARVIS_WIN_FAKE_STT")
    if fake is not None:
        if not fake:
            return 3
        print(fake); return 0
    enc = base64.b64encode(PS.encode("utf-16-le")).decode()
    try:
        r = subprocess.run(["powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", enc],
                           capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=60,
                           env={**os.environ, "JARVIS_STT_WAV": a[0]}, creationflags=0x08000000)
    except Exception as e:
        print(f"winstt: {e}", file=sys.stderr); return 3
    if r.returncode:
        return 3
    print(" ".join(r.stdout.split()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
