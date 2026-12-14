"""wininput.py: find, bring forward and type into terminal windows on Windows (for jarvis-term).

  python wininput.py windows                 every visible window: handle, program, title (tab-separated)
  python wininput.py focus TITLE             bring forward the first terminal window whose title contains TITLE
  python wininput.py send TITLE TEXT         type TEXT and Return into the one terminal window whose title contains TITLE

send is careful, like the Mac's: exactly one terminal window may carry the title (none or two: exit 1, nothing typed);
it is brought forward, and only if that same window is then the one in front, still with the title, is the text typed
(as Unicode key presses, so no character is read as a shortcut) and Return pressed. Exit 0 sent or focused, 1 not.

For the tests: JARVIS_WIN_FAKE_WINDOWS=<file> (lines "handle<TAB>program<TAB>title") stands in for the real windows,
and with it nothing is brought forward or typed: what would be is written to ~/.local/state/jarvis/windows/typed.log."""
import ctypes
import os
import sys
import time
from ctypes import wintypes
from pathlib import Path

TERMINALS = {"windowsterminal", "mintty", "wezterm-gui", "alacritty", "conemu64", "conemu", "tabby", "hyper",
             "conhost", "openconsole", "cmd", "powershell", "pwsh", "bash"}
FAKE = os.environ.get("JARVIS_WIN_FAKE_WINDOWS", "")
LOG = Path(os.environ.get("HOME") or Path.home()) / ".local/state/jarvis/windows/typed.log"

if os.name == "nt":
    u32 = ctypes.WinDLL("user32", use_last_error=True)
    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    k32.OpenProcess.restype = wintypes.HANDLE
    u32.GetForegroundWindow.restype = wintypes.HWND
    ULONG_PTR = ctypes.c_size_t

    class KEYBDINPUT(ctypes.Structure):
        _fields_ = [("wVk", wintypes.WORD), ("wScan", wintypes.WORD), ("dwFlags", wintypes.DWORD),
                    ("time", wintypes.DWORD), ("dwExtraInfo", ULONG_PTR)]

    class MOUSEINPUT(ctypes.Structure):
        _fields_ = [("dx", wintypes.LONG), ("dy", wintypes.LONG), ("mouseData", wintypes.DWORD),
                    ("dwFlags", wintypes.DWORD), ("time", wintypes.DWORD), ("dwExtraInfo", ULONG_PTR)]

    class _U(ctypes.Union):
        _fields_ = [("ki", KEYBDINPUT), ("mi", MOUSEINPUT)]

    class INPUT(ctypes.Structure):
        _fields_ = [("type", wintypes.DWORD), ("u", _U)]


def program(pid):
    h = k32.OpenProcess(0x1000, False, pid)
    if not h:
        return ""
    try:
        buf = ctypes.create_unicode_buffer(1024); n = wintypes.DWORD(1024)
        if not k32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(n)):
            return ""
        return os.path.splitext(os.path.basename(buf.value))[0]
    finally:
        k32.CloseHandle(h)


def title_of(hwnd):
    n = u32.GetWindowTextLengthW(hwnd)
    buf = ctypes.create_unicode_buffer(n + 1)
    u32.GetWindowTextW(hwnd, buf, n + 1)
    return buf.value


def windows():
    """[(hwnd, program, title)] of visible top-level windows with a title."""
    if FAKE:
        out = []
        for line in Path(FAKE).read_text(encoding="utf-8").splitlines():
            p = line.split("\t")
            if len(p) == 3:
                out.append((int(p[0]), p[1], p[2]))
        return out
    out = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def each(hwnd, _):
        if u32.IsWindowVisible(hwnd) and u32.GetWindowTextLengthW(hwnd):
            pid = wintypes.DWORD(); u32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            out.append((int(hwnd), program(pid.value), title_of(hwnd)))
        return True
    u32.EnumWindows(each, 0)
    return out


def terminals_with(title):
    want = title.lower()
    return [w for w in windows() if w[1].lower() in TERMINALS and want in w[2].lower()]


def log(line):
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(time.strftime("%Y-%m-%d %H:%M:%S") + "\t" + line + "\n")


def bring_forward(hwnd):
    if u32.IsIconic(hwnd):
        u32.ShowWindow(hwnd, 9)   # SW_RESTORE
    # Windows only lets the program in front hand focus over; a tap of Alt counts as the user's input
    u32.keybd_event(0x12, 0, 0, 0); u32.keybd_event(0x12, 0, 2, 0)
    u32.SetForegroundWindow(hwnd)
    time.sleep(0.35)
    return int(u32.GetForegroundWindow() or 0) == hwnd


def press(keys):
    arr = (INPUT * len(keys))(*keys)
    return u32.SendInput(len(keys), arr, ctypes.sizeof(INPUT)) == len(keys)


def key(vk=0, scan=0, flags=0):
    i = INPUT(); i.type = 1; i.u.ki = KEYBDINPUT(vk, scan, flags, 0, 0)
    return i


def type_text(text):
    keys = []
    data = text.encode("utf-16-le")
    for j in range(0, len(data), 2):
        unit = int.from_bytes(data[j:j + 2], "little")
        keys += [key(0, unit, 0x4), key(0, unit, 0x4 | 0x2)]   # KEYEVENTF_UNICODE, + KEYUP
    for start in range(0, len(keys), 200):
        if not press(keys[start:start + 200]):
            return False
    time.sleep(0.2)
    return press([key(0x0D), key(0x0D, 0, 0x2)])   # Return


def main(a):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if a[:1] == ["windows"]:
        for h, p, t in windows():
            print(f"{h}\t{p}\t{t}")
        return 0
    if a[:1] == ["focus"] and len(a) == 2:
        hits = terminals_with(a[1])
        if not hits:
            return 1
        if FAKE:
            log(f"focus\t{hits[0][2]}"); return 0
        return 0 if bring_forward(hits[0][0]) else 1
    if a[:1] == ["send"] and len(a) == 3:
        title, text = a[1], " ".join(a[2].split())
        if len(title.strip()) < 3 or not text:
            return 1
        hits = terminals_with(title)
        if len(hits) != 1:
            print(f"wininput: {len(hits)} terminal windows are called '{title}': typing into none", file=sys.stderr)
            return 1
        hwnd = hits[0][0]
        if FAKE:
            log(f"send\t{hits[0][2]}\t{text}"); return 0
        if not bring_forward(hwnd) or title.lower() not in title_of(hwnd).lower():
            print("wininput: that window didn't come to the front: typing nothing", file=sys.stderr); return 1
        return 0 if type_text(text) else 1
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
