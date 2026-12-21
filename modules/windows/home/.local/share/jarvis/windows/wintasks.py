#!/usr/bin/env python3
"""Jarvis on Windows: the kit's systemd user units, run by Windows Task Scheduler.

The kit keeps one source of truth for what runs when: the unit files in ~/.config/systemd/user. On Windows this file
turns them into scheduled tasks in the Task Scheduler folder \\Jarvis, and the systemctl, systemd-run and setsid
stand-ins (shims/) call it, so `systemctl --user enable --now jarvis-eod.timer` means the same thing on every system.

  wintasks.py systemctl [--user] enable|disable [--now] | start|stop|restart | is-active|is-enabled [--quiet]
                        | list-timers [--output=json] | list-units | show [-p A,B] | status | daemon-reload  UNIT...
  wintasks.py systemd-run [--user] [--unit=NAME] [--on-active=SPAN] [--scope] [-E VAR=value] COMMAND...
  wintasks.py setsid [-f] [-w] COMMAND...
  wintasks.py xml UNIT              print the task a unit becomes (what enable registers)
  wintasks.py run BASE              what a task runs: BASE.service's ExecStart, with its Restart= (no window)
  wintasks.py watch BASE            what a .path unit's task runs: watch its folders, start BASE.service on a change
  wintasks.py live                  exit 0 when this HOME is your real profile (tasks really get registered)
  wintasks.py check                 every enabled unit has its task (jarvis-kit doctor); prints the ones that don't
  wintasks.py remove-all            stop Jarvis's runs, delete every task it registered and the empty \\Jarvis folder
                                    (jarvis-kit uninstall); tasks it has no record of are never touched

One task per unit base name (jarvis-eod.timer + .service = \\Jarvis\\jarvis-eod); a watched folder (.path) gets its own
task, \\Jarvis\\<base>-watch, as it runs something else. A task runs `pythonw wintasks.py run <base>`: no console window.

Safety: tasks are registered only when HOME is your real Windows profile and JARVIS_WIN_TASKS isn't "off". From a test
HOME everything else happens (the task's XML is written to ~/.local/state/jarvis/windows/tasks/, the enabled list is
kept) but Task Scheduler is never touched; what would have been done is logged in tasks/schtasks.log."""
import ctypes
import json
import os
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path
from xml.sax.saxutils import escape

HOME = Path.home()                                  # USERPROFILE follows HOME (shims/python3, jrun-py)
UNITS = HOME / ".config/systemd/user"
STATE = HOME / ".local/state/jarvis/windows"
ENABLED = STATE / "units-enabled"                   # one unit name per line
TASKS = STATE / "tasks"                             # <task>.xml: what is (or, from a test HOME, would be) registered
RUN = STATE / "run"                                 # <name>.pid: Windows process ids of runs in progress
LAST = STATE / "last"                               # <base>.json: how the last run ended
LOGS = HOME / ".local/state/jarvis/logs"
RAN = HOME / ".local/state/jarvis/ran"              # <base>: touched each time a task starts its job
FOLDER = "\\Jarvis\\"
HERE = Path(__file__).resolve().parent
NO_WINDOW, DETACHED, NEW_GROUP, BREAKAWAY = 0x08000000, 0x00000008, 0x00000200, 0x01000000
DAYS = {"mon": "Monday", "tue": "Tuesday", "wed": "Wednesday", "thu": "Thursday", "fri": "Friday", "sat": "Saturday",
        "sun": "Sunday"}
ORDER = list(DAYS)


class Unsupported(ValueError):
    pass


# ------------------------------------------------------------------------------------------------ paths and safety
def posix(p):
    """C:\\Users\\x → /c/Users/x (what Git Bash calls it)."""
    s = str(p).replace("\\", "/")
    m = re.match(r"^([A-Za-z]):(/.*)?$", s)
    return f"/{m.group(1).lower()}{m.group(2) or '/'}" if m else s


def native(p):
    """/c/Users/x → C:/Users/x (what a Windows program calls it)."""
    m = re.match(r"^/([a-zA-Z])(/.*)?$", p)
    return f"{m.group(1).upper()}:{m.group(2) or '/'}" if m else p


def real_profile():
    """Your profile folder as Windows knows it (not from USERPROFILE or HOME, which a test sets)."""
    if os.name != "nt":
        return None
    buf = ctypes.create_unicode_buffer(260)
    if ctypes.windll.shell32.SHGetFolderPathW(None, 40, None, 0, buf) != 0:   # CSIDL_PROFILE
        return None
    return Path(buf.value)


def live():
    if os.environ.get("JARVIS_WIN_TASKS", "").lower() == "off":
        return False
    rp = real_profile()
    return bool(rp) and os.path.normcase(str(rp.resolve())) == os.path.normcase(str(HOME.resolve()))


def schtasks(*args):
    """Task Scheduler, only for your real profile; from a test HOME the call is only written down."""
    TASKS.mkdir(parents=True, exist_ok=True)
    if not live():
        with open(TASKS / "schtasks.log", "a", encoding="utf-8") as f:
            f.write("schtasks " + " ".join(args) + "\n")
        return 0, ""
    r = subprocess.run(["schtasks.exe", *args], capture_output=True, creationflags=NO_WINDOW)
    return r.returncode, console_text(r.stdout + r.stderr).strip()


def console_text(b):
    """What a Windows console tool printed, as text. It writes in the console's code page (850 on a Portuguese
    Windows, where the "ã" of "não" is byte C6), not UTF-8: decoding it as UTF-8 (Python's UTF-8 mode, which env.sh
    sets) failed in a reader thread and left no output at all, so a task was never made."""
    for enc in ("oem", "mbcs", "utf-8"):
        try:
            return b.decode(enc, errors="replace")
        except LookupError:   # "oem" and "mbcs" exist on Windows only
            continue
    return b.decode("latin-1")


def bash():
    return os.environ.get("JARVIS_BASH_W") or r"C:\Program Files\Git\usr\bin\bash.exe"


def bash_argv(argv):
    """argv run by Git Bash with the kit's environment (env.sh); exec honours the target's own first line."""
    return [bash(), "-c", 'PATH="/usr/bin:$PATH"; . "$1"; shift; exec "$@"', "jarvis", posix(HERE / "env.sh"), *argv]


def child_env(extra=None):
    e = dict(os.environ)
    e["HOME"] = posix(HOME)
    e.pop("JARVIS_WIN_ENV", None)   # env.sh sets PATH again, from the shims folder of this HOME
    e.update(extra or {})
    return e


def pythonw():
    w = Path(sys.executable).with_name("pythonw.exe")
    return str(w if w.exists() else sys.executable)


def spawn_detached(argv, log=None):
    """Start argv so it outlives the window and the shell that asked (Windows ends a console's children with it)."""
    out = open(log, "a", encoding="utf-8") if log else subprocess.DEVNULL
    for flags in (DETACHED | NEW_GROUP | BREAKAWAY, DETACHED | NEW_GROUP):
        try:
            return subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                                    cwd=str(HOME), env=child_env(), creationflags=flags, close_fds=True)
        except OSError:
            continue
    raise OSError(f"couldn't start {argv[0]}")


def alive(pid):
    try:
        pid = int(pid)
    except (TypeError, ValueError):
        return False
    if os.name != "nt":
        try:
            os.kill(pid, 0); return True
        except OSError:
            return False
    k = ctypes.windll.kernel32
    k.OpenProcess.restype = ctypes.c_void_p
    h = k.OpenProcess(0x1000, False, pid)
    if not h:
        return False
    code = ctypes.c_ulong()
    ok = k.GetExitCodeProcess(ctypes.c_void_p(h), ctypes.byref(code))
    k.CloseHandle(ctypes.c_void_p(h))
    return bool(ok) and code.value == 259


def kill_tree(pid):
    subprocess.run(["taskkill.exe", "/PID", str(pid), "/T", "/F"], capture_output=True, creationflags=NO_WINDOW)


# ------------------------------------------------------------------------------------------------ unit files
def base_of(unit):
    return re.sub(r"\.(service|timer|path)$", "", unit)


def full(unit):
    return unit if unit.endswith((".service", ".timer", ".path", ".scope")) or "*" in unit else unit + ".service"


def task_of(unit):
    return base_of(unit) + ("-watch" if unit.endswith(".path") else "")


def parse_unit(path):
    out, sec = {}, None
    try:
        lines = Path(path).read_text(encoding="utf-8").splitlines()
    except OSError:
        return out
    for line in lines:
        line = line.strip()
        if not line or line[0] in "#;":
            continue
        if line.startswith("[") and line.endswith("]"):
            sec = line[1:-1]; out.setdefault(sec, {}); continue
        if sec and "=" in line:
            k, v = line.split("=", 1)
            out[sec].setdefault(k.strip(), []).append(v.strip())
    return out


def last(P, sec, key, default=None):
    v = P.get(sec, {}).get(key)
    return v[-1] if v else default


def expand(s):
    return s.replace("%h", posix(HOME)).replace("%%", "%")


def seconds(s):
    """systemd time span → seconds ("30s", "10min", "2h", "1h 30min", "600")."""
    s = s.strip()
    if re.fullmatch(r"\d+(\.\d+)?", s):
        return float(s)
    mult = {"ms": 0.001, "s": 1, "sec": 1, "second": 1, "seconds": 1, "m": 60, "min": 60, "minute": 60, "minutes": 60,
            "h": 3600, "hr": 3600, "hour": 3600, "hours": 3600, "d": 86400, "day": 86400, "days": 86400}
    total = 0.0
    for n, u in re.findall(r"(\d+)\s*([a-z]+)", s.lower()):
        if u not in mult:
            raise Unsupported(f"time span: {s}")
        total += int(n) * mult[u]
    return total


def iso(sec):
    """seconds → an ISO 8601 duration (PT1H30M); 0 → PT0S."""
    sec = int(sec)
    h, rest = divmod(sec, 3600)
    m, s = divmod(rest, 60)
    return "PT" + (f"{h}H" if h else "") + (f"{m}M" if m else "") + (f"{s}S" if s or not (h or m) else "")


def read_enabled():
    try:
        return [l.strip() for l in ENABLED.read_text(encoding="utf-8").splitlines() if l.strip()]
    except OSError:
        return []


def write_enabled(units):
    STATE.mkdir(parents=True, exist_ok=True)
    seen = []
    for u in units:
        if u not in seen:
            seen.append(u)
    ENABLED.write_text("".join(u + "\n" for u in seen), encoding="utf-8")


# ------------------------------------------------------------------------------------------------ calendar
def _field(spec, lo, hi):
    """One calendar field ("*", "5", "9,14", "7..19", "0/5", "*/15") → None for any value, else a sorted list."""
    if spec in ("*", ""):
        return None
    vals = set()
    for part in spec.split(","):
        step = None
        if "/" in part:
            part, st = part.split("/", 1); step = int(st)
        if part == "*":
            a, b = lo, hi
        elif ".." in part:
            a, b = (int(x) for x in part.split("..", 1))
        else:
            a = int(part); b = hi if step else a
        for v in range(a, b + 1, step or 1):
            if lo <= v <= hi:
                vals.add(v)
    return sorted(vals)


def _days(spec):
    out = []
    for part in spec.lower().split(","):
        if ".." in part:
            a, b = (x[:3] for x in part.split("..", 1))
            i, j = ORDER.index(a), ORDER.index(b)
            out += ORDER[i:j + 1] if i <= j else ORDER[i:] + ORDER[:j + 1]
        else:
            if part[:3] not in DAYS:
                raise Unsupported(f"day: {part}")
            out.append(part[:3])
    return [d for d in ORDER if d in out]


def calendar(expr):
    """OnCalendar → (days or None, hours or None, minutes). A timezone at the end is dropped (Windows runs in local time)."""
    toks = [t for t in expr.split() if not re.fullmatch(r"@@.*@@|UTC|[A-Za-z]+/[A-Za-z_]+", t)]
    short = {"daily": "*-*-* 00:00", "hourly": "*-*-* *:00", "weekly": "Mon *-*-* 00:00"}
    if len(toks) == 1 and toks[0].lower() in short:
        toks = short[toks[0].lower()].split()
    days = None
    if toks and re.match(r"[A-Za-z]", toks[0]):
        days = _days(toks.pop(0))
    if toks and "-" in toks[0] and ":" not in toks[0]:
        if toks.pop(0) != "*-*-*":
            raise Unsupported(f"calendar date: {expr}")
    t = toks[0] if toks else "00:00"
    parts = t.split(":")
    if len(parts) < 2 or (len(parts) > 2 and parts[2] not in ("0", "00")):
        raise Unsupported(f"calendar time: {expr}")
    hours, mins = _field(parts[0], 0, 23), _field(parts[1], 0, 59)
    if mins is None:
        raise Unsupported(f"every minute: {expr}")
    return days, hours, mins


def _step(mins):
    if len(mins) < 2:
        return None
    d = mins[1] - mins[0]
    if 60 % d == 0 and all(b - a == d for a, b in zip(mins, mins[1:])) and len(mins) == 60 // d:
        return d
    return None


def calendar_triggers(expr, rnd=0):
    days, hours, mins = calendar(expr)
    sched = ("<ScheduleByWeek><DaysOfWeek>" + "".join(f"<{DAYS[d]} />" for d in days) +
             "</DaysOfWeek><WeeksInterval>1</WeeksInterval></ScheduleByWeek>") if days else \
        "<ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay>"
    rd = f"<RandomDelay>{iso(rnd)}</RandomDelay>" if rnd else ""

    def one(h, m, every=None):
        rep = (f"<Repetition><Interval>{every}</Interval><Duration>P1D</Duration>"
               "<StopAtDurationEnd>false</StopAtDurationEnd></Repetition>") if every else ""
        return (f"<CalendarTrigger>{rep}<StartBoundary>2026-01-01T{h:02d}:{m:02d}:00</StartBoundary>"
                f"<Enabled>true</Enabled>{rd}{sched}</CalendarTrigger>")

    out = []
    if hours is None:
        st = _step(mins)
        out = [one(0, mins[0], f"PT{st}M")] if st else [one(0, m, "PT1H") for m in mins]
    else:
        out = [one(h, m) for h in hours for m in mins]
    if len(out) > 48:
        raise Unsupported(f"too many start times for one task: {expr}")
    return out


def user_id():
    return f"{os.environ.get('USERDOMAIN', '')}\\{os.environ.get('USERNAME', '')}".lstrip("\\")


def logon_trigger(delay=0, every=0):
    rep = (f"<Repetition><Interval>{iso(every)}</Interval><StopAtDurationEnd>false</StopAtDurationEnd></Repetition>"
           if every else "")
    d = f"<Delay>{iso(delay)}</Delay>" if delay else ""
    return f"<LogonTrigger>{rep}<Enabled>true</Enabled><UserId>{escape(user_id())}</UserId>{d}</LogonTrigger>"


# ------------------------------------------------------------------------------------------------ a unit → a task
def task_xml(unit):
    """The Task Scheduler XML for one enabled unit (a .timer, a .path or a service started at logon)."""
    base = base_of(unit)
    S = parse_unit(UNITS / f"{base}.service")
    if not (UNITS / f"{base}.service").exists() and not unit.endswith(".path"):
        raise Unsupported(f"{base}.service not found in {UNITS}")
    timeout, persistent = 0, False
    if unit.endswith(".timer"):
        T = parse_unit(UNITS / unit).get("Timer", {})
        if not T:
            raise Unsupported(f"{unit} not found or has no [Timer]")
        rnd = int(seconds(T.get("RandomizedDelaySec", ["0"])[-1]))
        trig = [x for e in T.get("OnCalendar", []) for x in calendar_triggers(e, rnd)]
        boot = T.get("OnStartupSec", []) + T.get("OnBootSec", [])
        every = T.get("OnUnitActiveSec", [])
        if boot or every:
            trig.append(logon_trigger(int(seconds(boot[-1])) if boot else 0, int(seconds(every[-1])) if every else 0))
        if T.get("OnActiveSec"):
            raise Unsupported(f"{unit}: OnActiveSec")
        persistent = (T.get("Persistent", ["false"])[-1].lower() in ("true", "yes", "1"))
        t = last(S, "Service", "TimeoutStartSec")
        timeout = int(seconds(t)) if t and t != "infinity" else 0
        what, args, desc = "run", base, last(parse_unit(UNITS / unit), "Unit", "Description", base)
    elif unit.endswith(".path"):
        if not parse_unit(UNITS / unit).get("Path"):
            raise Unsupported(f"{unit} not found or has no [Path]")
        trig = [logon_trigger(15)]
        what, args, desc = "watch", base, last(parse_unit(UNITS / unit), "Unit", "Description", base)
    else:
        if not S.get("Install"):
            raise Unsupported(f"{unit} has no [Install] section: it is started by its timer, not enabled on its own")
        trig = [logon_trigger(10)]
        if last(S, "Service", "Type", "simple") == "oneshot":
            t = last(S, "Service", "TimeoutStartSec")
            timeout = int(seconds(t)) if t and t != "infinity" else 0
        what, args, desc = "run", base, last(S, "Unit", "Description", base)
    py = escape(str(HERE / "wintasks.py"))
    return f"""<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Author>jarvis-kit</Author><Description>{escape(desc)} ({escape(unit)})</Description><URI>{escape(FOLDER + task_of(unit))}</URI></RegistrationInfo>
  <Triggers>{"".join(trig)}</Triggers>
  <Principals><Principal id="Author"><UserId>{escape(user_id())}</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>{"true" if persistent else "false"}</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <ExecutionTimeLimit>{iso(timeout)}</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author"><Exec><Command>{escape(pythonw())}</Command><Arguments>"{py}" {what} {escape(args)}</Arguments><WorkingDirectory>{escape(str(HOME))}</WorkingDirectory></Exec></Actions>
</Task>
"""


def install(unit):
    """Register (or re-register) the task for an enabled unit."""
    xml = task_xml(unit)
    TASKS.mkdir(parents=True, exist_ok=True)
    f = TASKS / f"{task_of(unit)}.xml"
    # a task by that name that Jarvis didn't make (no record of it here) is someone else's: never overwritten
    if live() and not f.exists() and os.environ.get("JARVIS_WIN_TASKS_REPLACE") != "1":
        if schtasks("/Query", "/TN", FOLDER + task_of(unit))[0] == 0:
            raise Unsupported(f"Task Scheduler already has {FOLDER}{task_of(unit)} and Jarvis didn't make it: left alone "
                              "(JARVIS_WIN_TASKS_REPLACE=1 replaces it)")
    f.write_text(xml, encoding="utf-16")
    rc, out = schtasks("/Create", "/F", "/TN", FOLDER + task_of(unit), "/XML", str(f))
    if rc:
        raise Unsupported(f"Task Scheduler refused {task_of(unit)}: {out}")


def uninstall(unit):
    f = TASKS / f"{task_of(unit)}.xml"
    if f.exists():
        schtasks("/Delete", "/F", "/TN", FOLDER + task_of(unit))
        f.unlink()


def registered(unit):
    return (TASKS / f"{task_of(unit)}.xml").exists()


# ------------------------------------------------------------------------------------------------ running
def pid_of(name):
    try:
        return int((RUN / f"{name}.pid").read_text().strip())
    except (OSError, ValueError):
        return None


def running(name):
    p = pid_of(name)
    if p and alive(p):
        return True
    (RUN / f"{name}.pid").unlink(missing_ok=True)
    return False


def run(base):
    """What a task (or `systemctl start`) runs: the service's ExecStart in Git Bash, no window, with its Restart=."""
    S = parse_unit(UNITS / f"{base}.service")
    ex = (last(S, "Service", "ExecStart") or "").lstrip("-@+!")
    if not ex:
        print(f"wintasks: {base}.service has no ExecStart", file=sys.stderr); return 1
    argv = shlex.split(expand(ex))
    env = {}
    for e in S.get("Service", {}).get("Environment", []):
        for kv in shlex.split(e):
            k, _, v = kv.partition("="); env[k] = expand(v)
    restart = last(S, "Service", "Restart", "no")
    wait = max(1.0, seconds(last(S, "Service", "RestartSec", "1")))
    t = last(S, "Service", "TimeoutStartSec")
    limit = seconds(t) if t and t != "infinity" and last(S, "Service", "Type") == "oneshot" else None
    wd = native(expand(last(S, "Service", "WorkingDirectory", str(HOME))).lstrip("-"))
    for d in (RUN, LOGS, RAN, LAST):
        d.mkdir(parents=True, exist_ok=True)
    if running(base) and pid_of(base) != os.getpid():
        return 0   # already running (a second start does nothing, as with systemd)
    (RUN / f"{base}.pid").write_text(str(os.getpid()))
    rc = 0
    try:
        with open(LOGS / f"{base}.log", "a", encoding="utf-8") as log:
            while True:
                (RAN / base).touch()
                log.write(f"--- {time.strftime('%F %T')} start {ex}\n"); log.flush()
                p = subprocess.Popen(bash_argv(argv), stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                     cwd=wd if os.path.isdir(wd) else str(HOME), env=child_env(env), creationflags=NO_WINDOW)
                try:
                    rc = p.wait(timeout=limit)
                except subprocess.TimeoutExpired:
                    kill_tree(p.pid); rc = 124
                log.write(f"--- {time.strftime('%F %T')} exit {rc}\n"); log.flush()
                (LAST / f"{base}.json").write_text(json.dumps({"exit": rc, "ts": int(time.time())}))
                if restart == "always" or (restart in ("on-failure", "on-abnormal") and rc != 0):
                    time.sleep(wait); continue
                break
    finally:
        (RUN / f"{base}.pid").unlink(missing_ok=True)
    return rc


def watch(base):
    """A .path unit: look at its folders every few seconds; a change starts BASE.service (one run at a time)."""
    P = parse_unit(UNITS / f"{base}.path").get("Path", {})
    target = base_of(P.get("Unit", [f"{base}.service"])[-1])
    paths = [Path(native(expand(p))) for k in ("PathChanged", "PathModified", "DirectoryNotEmpty", "PathExists") for p in P.get(k, [])]
    every = float(os.environ.get("JARVIS_WATCH_EVERY", "3"))

    def stamp():
        out = []
        for p in paths:
            try:
                out.append((p.stat().st_mtime, len(os.listdir(p)) if p.is_dir() else 0))
            except OSError:
                out.append(None)
        return out

    RUN.mkdir(parents=True, exist_ok=True)
    (RUN / f"{base}-watch.pid").write_text(str(os.getpid()))
    was = stamp()
    try:
        while True:
            time.sleep(every)
            now = stamp()
            if now != was:
                was = now
                run(target)
    finally:
        (RUN / f"{base}-watch.pid").unlink(missing_ok=True)


def start(unit):
    base = base_of(unit)
    if unit.endswith(".timer"):
        return True   # a timer "starts" when it is registered; its job runs at the next trigger
    name = base + ("-watch" if unit.endswith(".path") else "")
    if running(name):
        return True
    spawn_detached([pythonw(), str(HERE / "wintasks.py"), "watch" if unit.endswith(".path") else "run", base])
    return True


def stop(unit):
    hit = False
    for name in (base_of(unit), base_of(unit) + "-watch") if not unit.endswith(".timer") else ():
        p = pid_of(name)
        if p and alive(p):
            kill_tree(p); hit = True
        (RUN / f"{name}.pid").unlink(missing_ok=True)
    return hit


def is_enabled(unit, en=None):
    return unit in (read_enabled() if en is None else en)


def active(unit):
    if unit.endswith((".timer", ".path")):
        on = is_enabled(unit) and registered(unit)
        return on and (running(base_of(unit) + "-watch") if unit.endswith(".path") and live() else on)
    return running(base_of(unit))


# ------------------------------------------------------------------------------------------------ the stand-ins
def systemctl(argv):
    flags = {"--user", "--no-pager", "--plain", "--no-legend", "--all", "--full", "-l", "--no-block", "--output=json", "--"}
    raw = list(argv)
    args = [a for a in raw if a not in flags]
    quiet = any(a in ("--quiet", "-q") for a in args)
    now = "--now" in args
    as_json = "--output=json" in raw
    props = []
    for i, a in enumerate(list(args)):
        if a in ("-p", "--property") and i + 1 < len(args):
            props += args[i + 1].split(",")
        elif a.startswith("--property="):
            props += a.split("=", 1)[1].split(",")
    args = [a for i, a in enumerate(args) if a not in ("--quiet", "-q", "--now", "-p", "--property")
            and not a.startswith("--property=") and not (i > 0 and args[i - 1] in ("-p", "--property"))]
    if not args:
        print(__doc__, file=sys.stderr); return 2
    cmd, units = args[0], [full(u) for u in args[1:]]
    rc = 0
    try:
        if cmd in ("enable", "disable"):
            en = read_enabled()
            for u in units:
                if cmd == "enable":
                    if not (UNITS / u).exists():
                        print(f"systemctl: unit {u} not found in {UNITS}", file=sys.stderr); rc = 1; continue
                    try:
                        install(u)
                    except Unsupported as e:
                        print(f"systemctl: {e}", file=sys.stderr); rc = 1; continue
                    except Exception as e:   # anything else still says which unit and why, instead of a traceback
                        print(f"systemctl: {u}: couldn't register its task ({type(e).__name__}: {e})", file=sys.stderr)
                        rc = 1; continue
                    if u not in en:
                        en.append(u)
                    write_enabled(en)
                    if now:
                        start(u)
                else:
                    en = [x for x in en if x != u]; write_enabled(en)
                    uninstall(u)
                    if now:
                        stop(u)
        elif cmd in ("start", "restart"):
            for u in units:
                if not (UNITS / u).exists():
                    print(f"systemctl: unit {u} not found", file=sys.stderr); rc = 5; continue
                if cmd == "restart":
                    stop(u); time.sleep(0.3)
                start(u)
        elif cmd == "stop":
            for u in units:
                stop(u)
        elif cmd == "is-active":
            states = [active(u) for u in units]
            if not quiet:
                for s in states:
                    print("active" if s else "inactive")
            rc = 0 if states and all(states) else 3
        elif cmd == "is-enabled":
            en = read_enabled(); states = [is_enabled(u, en) for u in units]
            if not quiet:
                for s in states:
                    print("enabled" if s else "disabled")
            rc = 0 if states and all(states) else 1
        elif cmd == "daemon-reload":
            for u in read_enabled():
                try:
                    install(u)
                except Unsupported as e:
                    print(f"systemctl: {e}", file=sys.stderr)
        elif cmd == "list-timers":
            rows = []
            for u in read_enabled():
                if not u.endswith(".timer"):
                    continue
                T = parse_unit(UNITS / u).get("Timer", {})
                lt = (LAST / f"{base_of(u)}.json")
                ts = json.loads(lt.read_text()).get("ts", 0) if lt.exists() else 0
                rows.append({"next": 0, "left": 0, "last": ts * 1000000, "passed": 0, "unit": u,
                             "activates": base_of(u) + ".service",
                             "when": "; ".join(T.get("OnCalendar", []) + [f"every {x}" for x in T.get("OnUnitActiveSec", [])])})
            if as_json:
                print(json.dumps([{k: v for k, v in r.items() if k != "when"} for r in rows]))
            else:
                for r in rows:
                    print(f"{r['unit']:<36} {r['when']}")
        elif cmd == "list-units":
            pats = units or ["*"]
            import fnmatch
            for f in sorted(RUN.glob("*.pid")) if RUN.exists() else []:
                name = f.stem
                if running(name) and any(fnmatch.fnmatch(name + ".service", p) or fnmatch.fnmatch(name, p) for p in pats):
                    print(f"{name}.service loaded active running {name}")
        elif cmd == "status":
            for u in units:
                print(f"{u}: {'active' if active(u) else 'inactive'} ({'enabled' if is_enabled(u) else 'disabled'}); "
                      f"log: {LOGS / (base_of(u) + '.log')}")
                rc = rc or (0 if active(u) else 3)
        elif cmd == "show":
            blocks = []
            for u in units:
                P = parse_unit(UNITS / u)
                st = {}
                lf = LAST / f"{base_of(u)}.json"
                if lf.exists():
                    st = json.loads(lf.read_text())
                act = active(u)
                failed = not act and st.get("exit") not in (None, 0) and u.endswith(".service")
                d = {"Id": u, "LoadState": "loaded" if (UNITS / u).exists() else "not-found",
                     "UnitFileState": "enabled" if is_enabled(u) else "disabled",
                     "ActiveState": "active" if act else "failed" if failed else "inactive",
                     "SubState": "running" if act else "failed" if failed else "dead",
                     "Result": "exit-code" if failed else "success",
                     "Description": last(P, "Unit", "Description", ""),
                     "TimersCalendar": " ".join(f"{{ OnCalendar={x} ; }}" for x in P.get("Timer", {}).get("OnCalendar", [])),
                     "LastTriggerUSec": int(st.get("ts", 0)) * 1000000}
                keys = props or list(d)
                blocks.append("\n".join(f"{k}={d.get(k, '')}" for k in keys))
            if blocks:
                print("\n\n".join(blocks))
        elif cmd in ("reset-failed", "cat", "mask", "unmask"):
            pass
        else:
            print(f"systemctl (Jarvis for Windows): '{cmd}' isn't supported", file=sys.stderr); rc = 2
    except Unsupported as e:
        print(f"systemctl: {e}", file=sys.stderr); rc = 1
    return rc


def systemd_run(argv):
    a = list(argv); unit = ""; delay = 0.0; scope = False; env = {}; wait = False
    VALUE = ("--unit", "-u", "--on-active", "-p", "--property", "-E", "--setenv", "--description",
             "--working-directory", "--slice")
    while a and a[0].startswith("-"):
        o = a.pop(0)
        if o == "--":
            break
        val = None
        if "=" in o and o.startswith("--"):
            o, val = o.split("=", 1)
        elif o in VALUE:
            val = a.pop(0) if a else ""
        if o in ("--unit", "-u"):
            unit = val
        elif o == "--on-active":
            delay = seconds(val)
        elif o in ("-E", "--setenv"):
            k, _, v = val.partition("="); env[k] = v
        elif o == "--scope":
            scope = True
        elif o in ("--wait", "-W"):
            wait = True
    if not a:
        print(__doc__, file=sys.stderr); return 2
    if scope or wait:
        return subprocess.run(bash_argv(a), env=child_env(env)).returncode
    name = base_of(unit) if unit else ""
    LOGS.mkdir(parents=True, exist_ok=True)
    spawn_detached([pythonw(), str(HERE / "wintasks.py"), "_detached", name or "-", str(delay), json.dumps(env), "--", *a])
    return 0


def detached(name, delay, env, argv):
    """Inside the detached helper: wait, then run argv with no window; its pid file says it's running."""
    name = "" if name == "-" else name
    for d in (RUN, LOGS):
        d.mkdir(parents=True, exist_ok=True)
    if name:
        (RUN / f"{name}.pid").write_text(str(os.getpid()))
    try:
        if float(delay):
            time.sleep(float(delay))
        with open(LOGS / f"run-{name or 'job'}.log", "a", encoding="utf-8") as log:
            p = subprocess.Popen(bash_argv(argv), stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                 cwd=str(HOME), env=child_env(json.loads(env)), creationflags=NO_WINDOW)
            return p.wait()
    finally:
        if name:
            (RUN / f"{name}.pid").unlink(missing_ok=True)


def setsid(argv):
    a = list(argv); wait = False
    while a and a[0] in ("-f", "--fork", "-w", "--wait", "-c", "--ctty"):
        wait = wait or a[0] in ("-w", "--wait"); a.pop(0)
    if not a:
        print("setsid [-f] [-w] COMMAND...", file=sys.stderr); return 2
    if wait:
        return subprocess.run(bash_argv(a), env=child_env()).returncode
    spawn_detached([pythonw(), str(HERE / "wintasks.py"), "_detached", "-", "0", "{}", "--", *a])
    return 0


DROP_FOLDER = r"""
$s = New-Object -ComObject Schedule.Service; $s.Connect()
try { $f = $s.GetFolder('\Jarvis') } catch { exit 0 }
if ($f.GetTasks(1).Count -eq 0 -and $f.GetFolders(0).Count -eq 0) { $s.GetFolder('\').DeleteFolder('Jarvis', 0) }
"""


def remove_all():
    """Uninstall: stop every run in progress and delete every task Jarvis registered (by its own records, so a task
    someone else keeps in \\Jarvis is never touched); then the \\Jarvis folder, if that left it empty."""
    n = 0
    if RUN.is_dir():
        for f in RUN.glob("*.pid"):
            p = pid_of(f.stem)
            if p and alive(p):
                kill_tree(p)
            f.unlink(missing_ok=True)
    if TASKS.is_dir():
        for f in TASKS.glob("*.xml"):
            schtasks("/Delete", "/F", "/TN", FOLDER + f.stem)
            f.unlink(missing_ok=True); n += 1
    ENABLED.unlink(missing_ok=True)
    if live():
        import base64
        enc = base64.b64encode(DROP_FOLDER.encode("utf-16-le")).decode()
        subprocess.run(["powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", enc],
                       capture_output=True, timeout=30, creationflags=NO_WINDOW)
    print(f"removed {n} task(s)")
    return 0


def check():
    """For jarvis-kit doctor: every enabled unit has its task in Task Scheduler. Prints the missing ones, exit 1 if any.
    From a test HOME (no real tasks) it checks the records only."""
    bad = []
    for u in read_enabled():
        if not registered(u):
            bad.append(f"{u}: not registered")
        elif live():
            rc, _ = schtasks("/Query", "/TN", FOLDER + task_of(u))
            if rc:
                bad.append(f"{u}: missing from Task Scheduler")
    for b in bad:
        print(b)
    return 1 if bad else 0


def main(argv):
    if not argv:
        print(__doc__, file=sys.stderr); return 2
    cmd, rest = argv[0], argv[1:]
    if cmd == "remove-all":
        return remove_all()
    if cmd == "check":
        return check()
    if cmd == "systemctl":
        return systemctl(rest)
    if cmd == "systemd-run":
        return systemd_run(rest)
    if cmd == "setsid":
        return setsid(rest)
    if cmd == "xml":
        try:
            print(task_xml(full(rest[0])), end="")
            return 0
        except (Unsupported, IndexError) as e:
            print(f"wintasks: {e}", file=sys.stderr); return 1
    if cmd == "run":
        return run(rest[0])
    if cmd == "watch":
        return watch(rest[0])
    if cmd == "live":
        return 0 if live() else 1
    if cmd == "_detached":
        name, delay, env = rest[0], rest[1], rest[2]
        return detached(name, delay, env, rest[4:] if rest[3:4] == ["--"] else rest[3:])
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
