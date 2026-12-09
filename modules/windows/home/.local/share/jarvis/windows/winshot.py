"""winshot.py: the window in front, as a PNG (for jarvis-look): Windows' own screen copy, no tool to install.

  python winshot.py active              the window in front, as JSON: {"hwnd", "app", "title", "pid"}
  python winshot.py window FILE.png     a picture of the window in front (what is on screen in its frame)

The copy is of the screen where the window is (BitBlt), so it shows what you see; a window partly off screen is cut to
the screen. For the tests: JARVIS_WIN_FAKE_SHOT=<png> is copied instead, and JARVIS_WIN_FAKE_WINDOWS as for wininput.py
names the window in front (its first line)."""
import ctypes
import json
import os
import shutil
import struct
import sys
import zlib
from ctypes import wintypes
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import wininput  # noqa: E402

if os.name == "nt":
    u32, g32 = ctypes.WinDLL("user32", use_last_error=True), ctypes.WinDLL("gdi32", use_last_error=True)
    try:
        ctypes.WinDLL("shcore").SetProcessDpiAwareness(2)   # real pixels, not scaled ones
    except (OSError, AttributeError):
        u32.SetProcessDPIAware()
    u32.GetForegroundWindow.restype = wintypes.HWND
    u32.GetDC.restype = wintypes.HDC
    g32.CreateCompatibleDC.restype = wintypes.HDC
    g32.CreateCompatibleBitmap.restype = wintypes.HBITMAP
    g32.SelectObject.restype = wintypes.HGDIOBJ
    g32.CreateCompatibleDC.argtypes = [wintypes.HDC]
    g32.CreateCompatibleBitmap.argtypes = [wintypes.HDC, ctypes.c_int, ctypes.c_int]
    g32.SelectObject.argtypes = [wintypes.HDC, wintypes.HGDIOBJ]
    g32.BitBlt.argtypes = [wintypes.HDC, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, wintypes.HDC,
                           ctypes.c_int, ctypes.c_int, wintypes.DWORD]
    g32.GetDIBits.argtypes = [wintypes.HDC, wintypes.HBITMAP, wintypes.UINT, wintypes.UINT, ctypes.c_void_p,
                              ctypes.c_void_p, wintypes.UINT]
    g32.DeleteObject.argtypes = [wintypes.HGDIOBJ]
    g32.DeleteDC.argtypes = [wintypes.HDC]
    u32.ReleaseDC.argtypes = [wintypes.HWND, wintypes.HDC]


def active():
    if wininput.FAKE:
        w = wininput.windows()
        return {"hwnd": w[0][0], "app": w[0][1], "title": w[0][2], "pid": 0} if w else {}
    h = u32.GetForegroundWindow()
    if not h:
        return {}
    pid = wintypes.DWORD()
    u32.GetWindowThreadProcessId(h, ctypes.byref(pid))
    return {"hwnd": int(h), "app": wininput.program(pid.value), "title": wininput.title_of(h), "pid": pid.value}


def frame(h):
    """The window's frame on screen, without the invisible resize border Windows 10 and 11 add around it."""
    r = wintypes.RECT()
    try:
        ok = ctypes.WinDLL("dwmapi").DwmGetWindowAttribute(wintypes.HWND(h), 9, ctypes.byref(r), ctypes.sizeof(r)) == 0
    except OSError:
        ok = False
    if not ok:
        u32.GetWindowRect(wintypes.HWND(h), ctypes.byref(r))
    sx, sy = u32.GetSystemMetrics(76), u32.GetSystemMetrics(77)   # the virtual screen: every monitor
    sw, sh = u32.GetSystemMetrics(78), u32.GetSystemMetrics(79)
    x0, y0 = max(r.left, sx), max(r.top, sy)
    x1, y1 = min(r.right, sx + sw), min(r.bottom, sy + sh)
    return x0, y0, max(0, x1 - x0), max(0, y1 - y0)


def png(path, w, h, bgra):
    """A PNG from top-down BGRA rows, with nothing but zlib."""
    rows = bytearray()
    stride = w * 4
    for y in range(h):
        row = bgra[y * stride:(y + 1) * stride]
        rgb = bytearray(w * 3)
        rgb[0::3], rgb[1::3], rgb[2::3] = row[2::4], row[1::4], row[0::4]
        rows += b"\0" + rgb

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)
    Path(path).write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(bytes(rows), 6)) + chunk(b"IEND", b""))


def window(path):
    fake = os.environ.get("JARVIS_WIN_FAKE_SHOT")
    if fake:
        shutil.copyfile(fake, path)
        return ""
    a = active()
    if not a:
        return "there's no window in front to look at"
    x, y, w, h = frame(a["hwnd"])
    if w < 2 or h < 2:
        return "the window in front isn't on the screen (minimized?)"
    screen = u32.GetDC(None)
    mem = g32.CreateCompatibleDC(screen)
    bmp = g32.CreateCompatibleBitmap(screen, w, h)
    old = g32.SelectObject(mem, bmp)
    try:
        if not g32.BitBlt(mem, 0, 0, w, h, screen, x, y, 0x00CC0020 | 0x40000000):   # SRCCOPY | CAPTUREBLT
            return "Windows didn't hand over the screen"

        class BMI(ctypes.Structure):
            _fields_ = [("biSize", wintypes.DWORD), ("biWidth", wintypes.LONG), ("biHeight", wintypes.LONG),
                        ("biPlanes", wintypes.WORD), ("biBitCount", wintypes.WORD), ("biCompression", wintypes.DWORD),
                        ("biSizeImage", wintypes.DWORD), ("biXPelsPerMeter", wintypes.LONG),
                        ("biYPelsPerMeter", wintypes.LONG), ("biClrUsed", wintypes.DWORD),
                        ("biClrImportant", wintypes.DWORD), ("colors", wintypes.DWORD * 3)]
        bi = BMI(); bi.biSize = 40; bi.biWidth = w; bi.biHeight = -h; bi.biPlanes = 1; bi.biBitCount = 32
        buf = ctypes.create_string_buffer(w * h * 4)
        g32.SelectObject(mem, old)
        if g32.GetDIBits(mem, bmp, 0, h, buf, ctypes.byref(bi), 0) != h:
            return "Windows didn't hand over the picture"
        png(path, w, h, buf.raw)
        return ""
    finally:
        g32.DeleteObject(bmp)
        g32.DeleteDC(mem)
        u32.ReleaseDC(None, screen)


def main(a):
    if a[:1] == ["active"]:
        print(json.dumps(active(), ensure_ascii=False))
        return 0
    if a[:1] == ["window"] and len(a) == 2:
        why = window(a[1])
        if why:
            print(f"winshot: {why}", file=sys.stderr)
            return 1
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
