"""Jarvis on Windows: loaded by every kit Python script (jrun-py puts this folder first on PYTHONPATH). Two things the
kit's scripts were written to rely on, made true on Windows without changing the scripts:

1. os.kill(pid, 0) asks "is that process still there?" On POSIX it sends nothing. On Windows Python sends
   TerminateProcess for any signal but Ctrl-C/Ctrl-Break, so the question would kill the process it asks about.
   Here signal 0 is a real check (OpenProcess + GetExitCodeProcess). signal.SIGHUP (missing on Windows) is SIGTERM.
2. subprocess starting a kit command by path or by name (jarvis-agent, notify-send ...): those are bash or Python
   scripts without a .exe, which Windows can't start by itself. A file that starts with "#!" is run with what its first
   line names (Git Bash's bash, or this Python), the way a POSIX kernel would. pass_fds (POSIX only: Windows Python
   stops on an assert) is dropped; start_new_session is ignored by Windows Python already.
3. os.killpg (stop a process and what it started): the process tree, through taskkill /T /F, and for a Git Bash
   process its whole process group (Git Bash's exec breaks Windows' parent links, so /T alone misses a script's children).
4. strftime's "%-d" (no leading zero, glibc's) is Windows' "%#d"; without this, time.strftime and datetime's strftime
   raise "Invalid format string"."""
import os
import sys

if os.name == "nt":
    import ctypes
    import signal
    import subprocess
    from ctypes import wintypes

    _k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    _k32.OpenProcess.restype = wintypes.HANDLE

    def _alive(pid):
        h = _k32.OpenProcess(0x1000, False, int(pid))   # PROCESS_QUERY_LIMITED_INFORMATION
        if not h:
            return ctypes.get_last_error() == 5   # access denied: it exists, it just isn't ours to look at
        code = wintypes.DWORD()
        ok = _k32.GetExitCodeProcess(h, ctypes.byref(code))
        _k32.CloseHandle(h)
        return bool(ok) and code.value == 259   # STILL_ACTIVE

    _os_kill = os.kill

    def _kill(pid, sig):
        if sig == 0:
            if not _alive(pid):
                raise ProcessLookupError(3, "No such process")
            return None
        return _os_kill(pid, sig)

    os.kill = _kill

    # Stopping a process and everything it started. taskkill /T follows Windows' parent links, and those break inside a
    # Git Bash script: its exec moves the process to a new Windows process (same Git Bash pid, new Windows pid), and a
    # child can outlive the Windows process that made it. Git Bash's process groups don't break. So: the process's
    # Windows descendants now, then every Git Bash process in their process groups (found and killed by a bash that
    # reads /proc with builtins only: a fork per entry is slow here), then taskkill /T /F on all of them.
    class _PE(ctypes.Structure):
        _fields_ = [("dwSize", wintypes.DWORD), ("cntUsage", wintypes.DWORD), ("th32ProcessID", wintypes.DWORD),
                    ("th32DefaultHeapID", ctypes.c_size_t), ("th32ModuleID", wintypes.DWORD),
                    ("cntThreads", wintypes.DWORD), ("th32ParentProcessID", wintypes.DWORD),
                    ("pcPriClassBase", ctypes.c_long), ("dwFlags", wintypes.DWORD), ("szExeFile", ctypes.c_wchar * 260)]

    _k32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE

    def _ctime(pid):
        h = _k32.OpenProcess(0x1000, False, int(pid))
        if not h:
            return None
        try:
            t = [wintypes.FILETIME() for _ in range(4)]
            if not _k32.GetProcessTimes(wintypes.HANDLE(h), *[ctypes.byref(x) for x in t]):
                return None
            return (t[0].dwHighDateTime << 32) | t[0].dwLowDateTime
        finally:
            _k32.CloseHandle(wintypes.HANDLE(h))

    def _tree(pid):
        """pid and its Windows descendants; a child counts only if it started after its parent (pids are reused)."""
        kids = {}
        snap = _k32.CreateToolhelp32Snapshot(0x2, 0)
        if snap and snap != wintypes.HANDLE(-1).value:
            try:
                e = _PE(); e.dwSize = ctypes.sizeof(e)
                ok = _k32.Process32FirstW(wintypes.HANDLE(snap), ctypes.byref(e))
                while ok:
                    kids.setdefault(e.th32ParentProcessID, []).append(e.th32ProcessID)
                    ok = _k32.Process32NextW(wintypes.HANDLE(snap), ctypes.byref(e))
            finally:
                _k32.CloseHandle(wintypes.HANDLE(snap))
        out, todo = [], [int(pid)]
        while todo:
            p = todo.pop()
            if p in out:
                continue
            out.append(p)
            born = _ctime(p)
            for c in kids.get(p, []):
                cb = _ctime(c)
                if c not in out and c != 0 and (born is None or cb is None or cb >= born):
                    todo.append(c)
        return out

    _GROUPS = ('want=" $* "; gs=" "; for p in /proc/[0-9]*; do x=""; read -r x < "$p/winpid" 2>/dev/null; '
               'case $want in *" $x "*) g=""; read -r g < "$p/pgid" 2>/dev/null; [ -n "$g" ] && gs="$gs$g "; esac; done; '
               '[ "$gs" = " " ] && exit 0; for p in /proc/[0-9]*; do y=""; read -r y < "$p/pgid" 2>/dev/null; '
               'case $gs in *" $y "*) x=""; read -r x < "$p/winpid" 2>/dev/null && echo "$x"; esac; done; '
               'for g in $gs; do [ "$g" -gt 1 ] && kill -9 -- "-$g" 2>/dev/null; done; exit 0')

    def _groups(pids):
        try:
            r = subprocess.run([_bash(), "-c", _GROUPS, "_"] + [str(p) for p in pids], capture_output=True, text=True,
                               timeout=60)
            return [int(x) for x in r.stdout.split() if x.isdigit()]
        except (OSError, subprocess.TimeoutExpired):
            return []

    def _killpg(pgid, sig):
        """Stop a process and everything it started, Git Bash's children included (see above)."""
        if not _alive(pgid):
            raise ProcessLookupError(3, "No such process")
        pids = _tree(pgid)
        pids += [p for p in _groups(pids) if p not in pids]
        live = [p for p in pids if _alive(p)]
        if live:
            subprocess.run(["taskkill", "/T", "/F"] + [a for p in live for a in ("/PID", str(p))], capture_output=True)
        if any(_alive(p) for p in live):
            _time.sleep(0.5)
            if any(_alive(p) for p in live):
                raise PermissionError(1, "taskkill failed")

    import time as _time

    if not hasattr(os, "killpg"):
        os.killpg = _killpg

    _strftime = _time.strftime

    def _wstrftime(fmt, *a):
        if isinstance(fmt, str) and "%-" in fmt:
            fmt = "%".join(part.replace("-", "#", 1) if part.startswith("-") else part for part in fmt.split("%"))
        return _strftime(fmt, *a)

    _time.strftime = _wstrftime   # datetime's strftime calls time.strftime too
    for _n in ("SIGHUP", "SIGQUIT", "SIGUSR1", "SIGUSR2", "SIGKILL"):
        if not hasattr(signal, _n):
            setattr(signal, _n, signal.SIGTERM)

    def _bash():
        return os.environ.get("JARVIS_BASH_W") or r"C:\Program Files\Git\usr\bin\bash.exe"

    def _find(prog):
        """A kit command given by path or by name, when it has no extension (so Windows' own search won't find it)."""
        if os.path.splitext(prog)[1]:
            return None
        if os.sep in prog or "/" in prog:
            return prog if os.path.isfile(prog) else None
        for d in os.environ.get("PATH", "").split(os.pathsep):
            f = os.path.join(d, prog)
            if d and os.path.isfile(f):
                return f
        return None

    def _rewrite(args):
        if isinstance(args, (str, bytes)) or not args:
            return args
        args = list(args)
        f = _find(str(args[0]))
        if not f:
            return args
        try:
            with open(f, "rb") as fh:
                first = fh.readline(300).decode("utf-8", "replace").strip()
        except OSError:
            return args
        if not first.startswith("#!"):
            return args
        parts = first[2:].split()
        if parts and parts[0].endswith("/env"):
            parts = parts[1:]
        if not parts:
            return args
        name = parts[0].rsplit("/", 1)[-1]
        script = f.replace("\\", "/")
        if name == "bash" or name == "sh":
            return [_bash()] + parts[1:] + [script] + args[1:]
        if name.startswith("python"):
            return [sys.executable] + parts[1:] + [f] + args[1:]
        return args

    class _Popen(subprocess.Popen):
        def __init__(self, args, *a, **kw):
            if not kw.get("shell"):
                args = _rewrite(args)
            kw.pop("pass_fds", None)
            super().__init__(args, *a, **kw)

    subprocess.Popen = _Popen
