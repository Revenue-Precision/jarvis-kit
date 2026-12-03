"""winproc.py: what `ps` says about a Windows process that isn't one of Git Bash's own (Claude Code's claude.exe,
a Windows Python, a terminal). Git Bash's /proc only has its own processes, and their numbers aren't Windows'.

  python winproc.py FIELDS PID...     one line per process still running: the fields, space-separated
                                      (FIELDS: pid, ppid, comm, args, joined by commas); exit 1 when none is

comm is the program's name without .exe; args is its command line as Windows has it. A field it can't read (another
user's process) is empty."""
import ctypes
import os
import sys
from ctypes import wintypes

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
ntdll = ctypes.WinDLL("ntdll")
k32.OpenProcess.restype = wintypes.HANDLE
k32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE


class PROCESSENTRY32W(ctypes.Structure):
    _fields_ = [("dwSize", wintypes.DWORD), ("cntUsage", wintypes.DWORD), ("th32ProcessID", wintypes.DWORD),
                ("th32DefaultHeapID", ctypes.c_size_t), ("th32ModuleID", wintypes.DWORD),
                ("cntThreads", wintypes.DWORD), ("th32ParentProcessID", wintypes.DWORD),
                ("pcPriClassBase", ctypes.c_long), ("dwFlags", wintypes.DWORD), ("szExeFile", ctypes.c_wchar * 260)]


def processes():
    """{pid: (ppid, exe name)} of every process now."""
    out = {}
    snap = k32.CreateToolhelp32Snapshot(0x2, 0)   # TH32CS_SNAPPROCESS
    if not snap or snap == wintypes.HANDLE(-1).value:
        return out
    try:
        e = PROCESSENTRY32W(); e.dwSize = ctypes.sizeof(e)
        ok = k32.Process32FirstW(snap, ctypes.byref(e))
        while ok:
            out[e.th32ProcessID] = (e.th32ParentProcessID, e.szExeFile)
            ok = k32.Process32NextW(snap, ctypes.byref(e))
    finally:
        k32.CloseHandle(snap)
    return out


def cmdline(pid):
    """The process's command line (Windows 8.1 and later: ProcessCommandLineInformation), or ""."""
    h = k32.OpenProcess(0x1000, False, pid)   # PROCESS_QUERY_LIMITED_INFORMATION
    if not h:
        return ""
    try:
        size = wintypes.ULONG(0)
        ntdll.NtQueryInformationProcess(h, 60, None, 0, ctypes.byref(size))
        if not size.value:
            return ""
        buf = ctypes.create_string_buffer(size.value)
        if ntdll.NtQueryInformationProcess(h, 60, buf, size, ctypes.byref(size)) != 0:
            return ""

        class US(ctypes.Structure):
            _fields_ = [("Length", wintypes.USHORT), ("MaximumLength", wintypes.USHORT), ("Buffer", ctypes.c_void_p)]
        us = US.from_buffer(buf)
        return ctypes.wstring_at(us.Buffer, us.Length // 2) if us.Buffer and us.Length else ""
    finally:
        k32.CloseHandle(h)


def main(argv):
    if len(argv) < 2:
        print(__doc__, file=sys.stderr); return 2
    fields = [f.strip() for f in argv[0].split(",") if f.strip()]
    procs = processes(); found = False
    for p in argv[1:]:
        try:
            pid = int(p)
        except ValueError:
            continue
        if pid not in procs:
            continue
        found = True
        ppid, exe = procs[pid]
        vals = []
        for f in fields:
            if f == "pid": vals.append(str(pid))
            elif f == "ppid": vals.append(str(ppid))
            elif f in ("comm", "ucomm"): vals.append(os.path.splitext(exe)[0])
            elif f in ("args", "cmd", "command"): vals.append(" ".join(cmdline(pid).split()) or exe)
            else: vals.append("")
        print(" ".join(vals))
    return 0 if found else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
