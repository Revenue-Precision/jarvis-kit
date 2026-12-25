#!/usr/bin/env python3
"""Jarvis on macOS: the kit's systemd user units, run by launchd.

The kit keeps one source of truth for what runs when: the unit files in ~/.config/systemd/user. On a Mac this module
turns them into LaunchAgents, and the `systemctl` and `systemd-run` stand-ins next to it (shims/) call it, so
`systemctl --user enable --now jarvis-night.timer` means the same thing on both systems.

One LaunchAgent per unit base name: jarvis-trust.service + .timer + .path become com.jarvis.jarvis-trust, with the
triggers of whichever of them are enabled.

  launchd.py plist <unit>...        print the plist for a unit's base name (what enable would install)
  launchd.py calendar "<OnCalendar>" print the StartCalendarInterval entries for one expression (tests)
  launchd.py outside                 the timers and watched folders launchd runs although they aren't on the enabled
                                     list (jarvis-kit doctor names them: systemctl --user enable <unit> hands them over)
"""
import json, os, plistlib, re, shlex, subprocess, sys, time
from pathlib import Path

HOME = Path.home()
UNITS = HOME / ".config/systemd/user"
STATE = HOME / ".local/state/jarvis/mac"
ENABLED = STATE / "units-enabled"            # one unit name per line
AGENTS = HOME / "Library/LaunchAgents"       # enabled units: loaded at every login
TRANSIENT = STATE / "launchd"                # started but not enabled: this login only
RUN = STATE / "run"                          # <unit>.pid for systemd-run stand-ins
LOGS = HOME / ".local/state/jarvis/logs"
RAN = HOME / ".local/state/jarvis/ran"       # <base>: touched each time launchd starts the job (see RAN_SH)
RAN_SH = STATE / "ran.sh"                    # BASH_ENV of every job: the start stamp, and one computer an hour
BYHAND = STATE / "byhand"                    # <base>: somebody started it just now, so it isn't a scheduled run
PREFIX = "com.jarvis."
DAYS = {"sun": 0, "mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6}


class Unsupported(ValueError):
    pass


def base_of(unit):
    return re.sub(r"\.(service|timer|path)$", "", unit)


def label_of(unit):
    return PREFIX + base_of(unit)


def parse_unit(path):
    """{section: {key: [values]}} of a unit file (repeated keys keep every value)."""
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


def seconds(s):
    """systemd time span → seconds ("30s", "10min", "2h", "1h 30min", "600")."""
    s = s.strip()
    if re.fullmatch(r"\d+", s):
        return int(s)
    mult = {"us": 0, "ms": 0, "s": 1, "sec": 1, "second": 1, "seconds": 1, "m": 60, "min": 60, "minute": 60,
            "minutes": 60, "h": 3600, "hr": 3600, "hour": 3600, "hours": 3600, "d": 86400, "day": 86400, "days": 86400}
    total = 0
    for n, u in re.findall(r"(\d+)\s*([a-z]+)", s.lower()):
        if u not in mult:
            raise Unsupported(f"time span: {s}")
        total += int(n) * mult[u]
    return total


def _field(spec, lo, hi):
    """One calendar field ("*", "5", "9,14", "7..19", "0/5", "*/15") → None for any value, else a sorted list."""
    if spec == "*":
        return None
    vals = set()
    for part in spec.split(","):
        step = 1
        if "/" in part:
            part, st = part.split("/", 1); step = int(st)
            start, end = (lo, hi) if part == "*" else (int(part.split("..")[0]), int(part.split("..")[1]) if ".." in part else hi)
        elif ".." in part:
            a, b = part.split(".."); start, end = int(a), int(b)
        else:
            start = end = int(part)
        if not (lo <= start <= hi and lo <= end <= hi and step > 0):
            raise Unsupported(f"calendar field: {spec}")
        vals.update(range(start, end + 1, step))
    return sorted(vals)


def _weekdays(spec):
    out = set()
    for part in spec.split(","):
        if ".." in part:
            a, b = (DAYS[x[:3].lower()] for x in part.split(".."))
            d = a
            while True:
                out.add(d)
                if d == b: break
                d = (d + 1) % 7
        else:
            out.add(DAYS[part[:3].lower()])
    return sorted(out)


def calendar(expr):
    """An OnCalendar expression → a list of StartCalendarInterval dicts.

    Handles what the kit's timers use: an optional weekday list or range, an optional *-*-* date, and a time whose
    hour and minute may be a value, a list, a range, a step or *. A timezone suffix is dropped: launchd runs in the
    Mac's own timezone."""
    e = expr.strip()
    low = e.lower()
    simple = {"hourly": "*:00", "daily": "00:00", "midnight": "00:00", "weekly": "Mon 00:00"}
    if low in simple:
        e = simple[low]
    toks = e.split()
    if toks and re.fullmatch(r"[A-Za-z]+/[A-Za-z_]+|UTC", toks[-1]):   # Europe/Lisbon, UTC
        toks.pop()
    wd = None
    if toks and re.fullmatch(r"[A-Za-z]{3,}((\.\.|,)[A-Za-z]{3,})*", toks[0]):
        wd = _weekdays(toks.pop(0))
    month = day = None
    if toks and "-" in toks[0]:
        parts = toks.pop(0).split("-")
        if len(parts) != 3 or parts[0] != "*":
            raise Unsupported(f"calendar date: {expr}")
        month, day = _field(parts[1], 1, 12), _field(parts[2], 1, 31)
    tm = toks.pop(0) if toks else "00:00"
    if toks:
        raise Unsupported(f"calendar: {expr}")
    hm = tm.split(":")
    if len(hm) not in (2, 3):
        raise Unsupported(f"calendar time: {expr}")
    hours, minutes = _field(hm[0], 0, 23), _field(hm[1], 0, 59)
    out = [{}]
    for key, vals in (("Month", month), ("Day", day), ("Weekday", wd), ("Hour", hours), ("Minute", minutes)):
        if vals is None:
            continue
        out = [dict(d, **{key: v}) for d in out for v in vals]
    if len(out) > 400:
        raise Unsupported(f"calendar expands to {len(out)} entries: {expr}")
    return out


def kit_path():
    """The PATH LaunchAgents run with: the same one env.sh gives the kit's scripts."""
    env = HOME / ".local/share/jarvis/mac/env.sh"
    try:
        p = subprocess.run(["/bin/bash", "-c", f'unset JARVIS_MAC_ENV; . "{env}"; printf %s "$PATH"'],
                           capture_output=True, text=True, timeout=10,
                           env={"HOME": str(HOME), "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
                                **({"JARVIS_OS_OVERRIDE": os.environ["JARVIS_OS_OVERRIDE"]} if "JARVIS_OS_OVERRIDE" in os.environ else {})}).stdout
    except Exception:
        p = ""
    return p or f"{HOME}/.local/share/jarvis/mac/shims:{HOME}/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"


def expand(s):
    return s.replace("%h", str(HOME)).replace("%%", "%")


def read_enabled():
    try:
        return [l.strip() for l in ENABLED.read_text().splitlines() if l.strip()]
    except OSError:
        return []


def write_enabled(names):
    STATE.mkdir(parents=True, exist_ok=True)
    tmp = ENABLED.with_suffix(".tmp")
    tmp.write_text("".join(n + "\n" for n in sorted(set(names))))
    tmp.replace(ENABLED)


def build(base, triggers=None, path=None):
    """The LaunchAgent dict for a base name.

    triggers: which of "<base>.service", "<base>.timer", "<base>.path" count as enabled (default: the enabled list).
    A long-running service (Restart=...) is kept alive; a oneshot runs when one of its triggers fires."""
    if triggers is None:
        triggers = [u for u in read_enabled() if base_of(u) == base]
    svc = parse_unit(UNITS / f"{base}.service")
    if not svc.get("Service", {}).get("ExecStart"):
        raise Unsupported(f"{base}.service has no ExecStart (is the unit installed?)")
    S = svc["Service"]
    argv = shlex.split(expand(S["ExecStart"][-1].lstrip("-@+!")))
    # launchd gives a job no locale; without one pbcopy and Python mangle anything that isn't plain ASCII
    env = {"PATH": path or kit_path(), "HOME": str(HOME), "LC_CTYPE": "en_US.UTF-8",
           # launchd keeps no record of when a job started: bash reads BASH_ENV first, and ran.sh notes the time
           "BASH_ENV": str(RAN_SH), "JARVIS_RAN": str(RAN / base)}
    for e in S.get("Environment", []):
        for kv in shlex.split(expand(e)):
            if "=" in kv:
                k, v = kv.split("=", 1); env[k] = v
    d = {"Label": PREFIX + base, "ProgramArguments": argv, "EnvironmentVariables": env,
         "WorkingDirectory": str(HOME), "LimitLoadToSessionType": "Aqua",
         "AbandonProcessGroup": True,   # a job may leave things running (the voice, an app it opened)
         "StandardOutPath": str(LOGS / f"{base}.log"), "StandardErrorPath": str(LOGS / f"{base}.log")}
    if S.get("Nice"):
        d["Nice"] = int(S["Nice"][-1])
    restart = (S.get("Restart") or ["no"])[-1]
    long_running = restart in ("always", "on-failure", "on-abnormal", "on-abort")
    # No ProcessType for timers and watched folders: launchd then treats them as "Standard". ("Background" would run
    # everything a job starts, Claude and the voice included, throttled and on the efficiency cores only.)
    if long_running:
        d["ProcessType"] = "Interactive"   # the listeners talk to you: no throttling at all
    if f"{base}.service" in triggers or not any(t.endswith((".timer", ".path")) for t in triggers):
        if long_running:
            d["KeepAlive"] = True if restart == "always" else {"SuccessfulExit": False}
            d["RunAtLoad"] = True
            d["ThrottleInterval"] = max(10, seconds((S.get("RestartSec") or ["10"])[-1]))
        elif f"{base}.service" in triggers and svc.get("Install", {}).get("WantedBy"):
            d["RunAtLoad"] = True
    if f"{base}.timer" in triggers:
        if not runs_in_bash(argv[0]):   # ran.sh asks jarvis-claim first; what isn't bash is started by one that reads it
            d["ProgramArguments"] = ["/bin/bash", "-c", 'exec "$@"', base, *argv]
        T = parse_unit(UNITS / f"{base}.timer").get("Timer", {})
        cal = []
        for expr in T.get("OnCalendar", []):
            cal += calendar(expr)
        if cal:
            d["StartCalendarInterval"] = cal[0] if len(cal) == 1 else cal
        every = T.get("OnUnitActiveSec") or T.get("OnUnitInactiveSec")
        if every:
            d["StartInterval"] = max(10, seconds(every[-1]))
        if T.get("OnBootSec") or T.get("OnStartupSec") or T.get("OnActiveSec"):
            d["RunAtLoad"] = True
        if not cal and not every and "RunAtLoad" not in d:
            raise Unsupported(f"{base}.timer has no schedule this Mac version understands")
    if f"{base}.path" in triggers:
        P = parse_unit(UNITS / f"{base}.path").get("Path", {})
        watch = [expand(p) for k in ("PathChanged", "PathModified", "PathExists", "DirectoryNotEmpty") for p in P.get(k, [])]
        if watch:
            d["WatchPaths"] = watch
            d["ThrottleInterval"] = max(d.get("ThrottleInterval", 0), 10)
    return d


def runs_in_bash(prog):
    """Is this program a bash script (which reads BASH_ENV, so ran.sh, before its first line)?"""
    try:
        with open(prog, "rb") as f:
            line = f.readline(200)
    except OSError:
        return True   # not there: launchd's own error says it best
    return line.startswith(b"#!") and any(w.endswith(b"bash") for w in line[2:].split()[:2])


def plist_bytes(d):
    return plistlib.dumps(d, sort_keys=True)


def write_ran_sh():
    """The few lines every job's bash reads first (BASH_ENV): touch the job's start stamp, then forget both names so
    nothing the job starts touches it again. A run its timer started (launchd doesn't say what did: the enabled list has
    the timer, and start() left no mark) asks jarvis-claim whether another computer has this hour's run, and ends there
    when it has; any other answer, or none, and the job goes on."""
    text = ('# Jarvis for Mac (launchd.py): note when launchd started this job, for the Agents view\n'
            'if [ -n "${JARVIS_RAN:-}" ]; then mkdir -p "${JARVIS_RAN%/*}" 2>/dev/null && : > "$JARVIS_RAN" 2>/dev/null; fi\n'
            '_ran=${JARVIS_RAN##*/}; unset JARVIS_RAN BASH_ENV\n'
            '# an agent that is on on several computers runs on one of them each hour (jarvis-claim --help)\n'
            f'_hand="{BYHAND}/$_ran"\n'
            'if [ -z "$_ran" ]; then :\n'
            'elif [ -n "$(find "$_hand" -mmin -1 2>/dev/null)" ]; then rm -f "$_hand"   # started by hand\n'
            f'elif grep -qxF "$_ran.timer" "{ENABLED}" 2>/dev/null; then\n'
            '  "$HOME/.local/bin/jarvis-claim" check "$_ran" "$_ran.timer"; [ $? -eq 75 ] && exit 0\n'
            'fi\n'
            'unset _ran _hand\n')
    try:
        if not RAN_SH.is_file() or RAN_SH.read_text() != text:
            STATE.mkdir(parents=True, exist_ok=True)
            tmp = RAN_SH.with_suffix(".tmp"); tmp.write_text(text); tmp.replace(RAN_SH)
    except OSError:
        pass


# ---------------------------------------------------------------------------------------------- launchctl
def domain():
    return f"gui/{os.getuid()}"


def launchctl(*args, check=False):
    try:
        return subprocess.run(["launchctl", *args], capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired) as e:
        if check:
            raise
        return subprocess.CompletedProcess(args, 127, "", str(e))


def loaded(base):
    return launchctl("print", f"{domain()}/{PREFIX}{base}").returncode == 0


def running(base):
    r = launchctl("print", f"{domain()}/{PREFIX}{base}")
    return r.returncode == 0 and re.search(r"^\s*state = running", r.stdout, re.M) is not None


def unload(base):
    if loaded(base):
        launchctl("bootout", f"{domain()}/{PREFIX}{base}")
        for _ in range(20):   # bootout returns before the job is gone
            if not loaded(base): break
            time.sleep(0.1)


class NotLoaded(Unsupported):
    """The agent is written and enabled, but launchd wouldn't load it just now."""


def bootstrap(base, dst):
    """Load an agent into launchd, and say so when launchd refuses (switched off under Login Items, no desktop session
    as over ssh, a plist it won't take): a job that looks enabled but never runs is the worst outcome."""
    r = launchctl("bootstrap", domain(), str(dst))
    if r.returncode != 0 and not loaded(base):
        why = (r.stderr or r.stdout or "").strip() or f"launchctl exit {r.returncode}"
        raise NotLoaded(f"launchd didn't load {PREFIX}{base} ({why}). It is set up and starts at your next login. If you "
                        "switched it off, turn it back on in System Settings › General › Login Items (Login Items & "
                        "Extensions on macOS 15).")


def install(base, now=True):
    """(Re)write the LaunchAgent for a base name from the enabled list and load it. Returns the plist path, or None
    when nothing of this base is enabled (the agent is removed)."""
    enabled = [u for u in read_enabled() if base_of(u) == base]
    dst = AGENTS / f"{PREFIX}{base}.plist"
    if not enabled:
        unload(base); dst.unlink(missing_ok=True); return None
    data = plist_bytes(build(base, enabled))
    AGENTS.mkdir(parents=True, exist_ok=True); LOGS.mkdir(parents=True, exist_ok=True); write_ran_sh()
    changed = not dst.exists() or dst.read_bytes() != data
    if changed:
        tmp = dst.with_suffix(".tmp"); tmp.write_bytes(data); tmp.replace(dst)
    (TRANSIENT / dst.name).unlink(missing_ok=True)
    if now:
        if changed:
            unload(base)
        if not loaded(base):
            bootstrap(base, dst)
    return dst


def start(base):
    """systemctl start: run it now. A unit that isn't enabled is loaded for this login only."""
    write_ran_sh()
    try:
        BYHAND.mkdir(parents=True, exist_ok=True); (BYHAND / base).touch()
    except OSError:
        pass
    if not loaded(base):
        dst = AGENTS / f"{PREFIX}{base}.plist"
        if not dst.exists():
            d = build(base, [f"{base}.service"])
            TRANSIENT.mkdir(parents=True, exist_ok=True); LOGS.mkdir(parents=True, exist_ok=True)
            dst = TRANSIENT / f"{PREFIX}{base}.plist"; dst.write_bytes(plist_bytes(d))
        bootstrap(base, dst)
        if running(base):
            return True
    return launchctl("kickstart", f"{domain()}/{PREFIX}{base}").returncode == 0


def stop(base):
    """systemctl stop: stop it now (an enabled unit comes back at the next login, as on Linux)."""
    unload(base)
    (TRANSIENT / f"{PREFIX}{base}.plist").unlink(missing_ok=True)


# ---------------------------------------------------------------------------------------------- when timers run
# launchd keeps no record of when a job last ran or runs next, so `systemctl show` and `list-timers --output=json`
# (what jarvis-agents reads) work it out: next from the timer's own schedule, last from the log launchd writes to.
def next_fire(entries, after):
    """When a list of StartCalendarInterval entries next fires after `after` (epoch seconds, in the Mac's own time)."""
    import datetime as dt
    start = dt.datetime.fromtimestamp(after).replace(second=0, microsecond=0) + dt.timedelta(minutes=1)
    best = None
    for e in entries:
        hours = [e["Hour"]] if "Hour" in e else range(24)
        mins = [e["Minute"]] if "Minute" in e else range(60)
        days = 367 if best is None else (best.date() - start.date()).days + 1
        for d in range(days):
            day = start.date() + dt.timedelta(days=d)
            if "Month" in e and day.month != e["Month"]:
                continue
            if "Day" in e and day.day != e["Day"]:
                continue
            if "Weekday" in e and day.isoweekday() % 7 != e["Weekday"] % 7:
                continue
            hit = next((t for t in (dt.datetime(day.year, day.month, day.day, h, m) for h in hours for m in mins)
                        if t >= start), None)
            if hit:
                best = hit if best is None or hit < best else best
                break
    return int(best.timestamp()) if best else None


def last_run(base):
    """When the job last started: its start stamp (ran.sh), else the last time launchd wrote to its log (None when
    there is neither)."""
    try:
        return int((RAN / base).stat().st_mtime)
    except OSError:
        pass
    try:
        st = (LOGS / f"{base}.log").stat()
    except OSError:
        return None
    return int(st.st_mtime) if st.st_size else None


def loaded_at(base):
    """When the agent was last written for launchd (StartInterval counts from its load), or None."""
    for d in (AGENTS, TRANSIENT):
        try:
            return int((d / f"{PREFIX}{base}.plist").stat().st_mtime)
        except OSError:
            pass
    return None


def timer_times(base, now=None):
    """(next, last) run of <base>.timer, epoch seconds or None."""
    now = int(now or time.time())
    T = parse_unit(UNITS / f"{base}.timer").get("Timer", {})
    last = last_run(base)
    cands, cal = [], []
    for expr in T.get("OnCalendar", []):
        try:
            cal += calendar(expr)
        except Unsupported:
            pass
    if cal:
        n = next_fire(cal, now)
        if n:
            cands.append(n)
    every = T.get("OnUnitActiveSec") or T.get("OnUnitInactiveSec")
    if every:
        try:
            secs = max(10, seconds(every[-1]))
            n = (last or loaded_at(base) or now) + secs
            if n <= now:
                n += ((now - n) // secs + 1) * secs
            cands.append(n)
        except Unsupported:
            pass
    return (min(cands) if cands else None), last


# ---------------------------------------------------------------------------------------------- agents outside the list
# An agent can be scheduled by launchd without being on the enabled list: its LaunchAgent written by an older Jarvis,
# or by hand, or the list lost. It runs all the same, so the read-only views (is-enabled, is-active, show, list-timers)
# count it as switched on. Nothing rewrites it: daemon-reload and install() go by the list only. `enable` puts it on
# the list (and rewrites its LaunchAgent from the unit files); `disable` removes it, as for any other.
TRIGGER_KEYS = {".timer": ("StartCalendarInterval", "StartInterval"), ".path": ("WatchPaths", "QueueDirectories")}


def agent_plist(base):
    """The LaunchAgent written for a base name, as a dict (None when there is none, or it can't be read)."""
    try:
        d = plistlib.loads((AGENTS / f"{PREFIX}{base}.plist").read_bytes())
    except Exception:
        return None
    return d if isinstance(d, dict) and d.get("Label", PREFIX + base) == PREFIX + base else None


def outside(unit, enabled=None):
    """Is this timer or watched folder scheduled by launchd although it isn't on the enabled list? (Its unit file is
    here, its LaunchAgent has that kind of trigger, and launchd has it loaded.)"""
    kind = unit[unit.rfind("."):]
    if kind not in TRIGGER_KEYS or unit in (read_enabled() if enabled is None else enabled):
        return False
    if not (UNITS / unit).is_file():
        return False
    d = agent_plist(base_of(unit))
    return bool(d) and any(d.get(k) for k in TRIGGER_KEYS[kind]) and loaded(base_of(unit))


def outside_units(enabled=None):
    """Every timer and watched folder launchd schedules from outside the enabled list."""
    en = read_enabled() if enabled is None else enabled
    out = []
    for f in sorted(AGENTS.glob(f"{PREFIX}*.plist")) if AGENTS.is_dir() else []:
        base = f.name[len(PREFIX):-len(".plist")]
        out += [u for u in (f"{base}.timer", f"{base}.path") if outside(u, en)]
    return out


def is_enabled(unit, enabled=None):
    en = read_enabled() if enabled is None else enabled
    return unit in en or outside(unit, en)


def switched_on():
    """The enabled list, plus what launchd schedules from outside it (what the read-only views show)."""
    en = read_enabled()
    return en + [u for u in outside_units(en) if u not in en]


def plist_times(base, now=None):
    """(next, last) run from the LaunchAgent's own schedule (StartCalendarInterval, StartInterval), for an agent
    scheduled outside the list: its unit file may say something else, but this is what launchd runs."""
    now = int(now or time.time())
    d = agent_plist(base) or {}
    last = last_run(base)
    if last is None and d.get("StandardOutPath"):   # an older LaunchAgent may log somewhere else
        try:
            st = Path(d["StandardOutPath"]).stat()
            last = int(st.st_mtime) if st.st_size else None
        except OSError:
            pass
    cands = []
    cal = d.get("StartCalendarInterval")
    cal = [cal] if isinstance(cal, dict) else cal if isinstance(cal, list) else []
    cal = [e for e in cal if isinstance(e, dict)]
    if cal:
        n = next_fire(cal, now)
        if n:
            cands.append(n)
    every = d.get("StartInterval")
    if isinstance(every, int) and every > 0:
        secs = max(10, every)
        n = (last or loaded_at(base) or now) + secs
        if n <= now:
            n += ((now - n) // secs + 1) * secs
        cands.append(n)
    return (min(cands) if cands else None), last


def job_state(base):
    """{"running", "exit" (the last exit code, None when it never exited; -1 when a signal ended it), "signal",
    "loaded"} from launchctl print."""
    r = launchctl("print", f"{domain()}/{PREFIX}{base}")
    if r.returncode != 0:
        return {"running": False, "exit": None, "signal": False, "loaded": False}
    m = re.search(r"^\s*last exit code = (-?\d+)", r.stdout, re.M)
    sig = re.search(r"^\s*last terminating signal = ", r.stdout, re.M) is not None
    code = int(m.group(1)) if m else (-1 if sig else None)
    return {"running": re.search(r"^\s*state = running", r.stdout, re.M) is not None,
            "exit": code, "signal": sig and not m, "loaded": True}


# ---------------------------------------------------------------------------------------------- transient units
def pid_alive(pid):
    try:
        os.kill(pid, 0); return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def transient(unit=None):
    """{unit: pid} of live systemd-run stand-ins (stale pid files are cleared)."""
    out = {}
    if not RUN.is_dir():
        return out
    for f in RUN.glob("*.pid"):
        try:
            pid = int(f.read_text().strip())
        except (OSError, ValueError):
            pid = 0
        if pid and pid_alive(pid):
            out[f.stem] = pid
        else:
            f.unlink(missing_ok=True)
    if unit is not None:
        return {k: v for k, v in out.items() if k in (unit, base_of(unit))}
    return out


def main(a):
    if a[:1] == ["plist"] and len(a) > 1:
        sys.stdout.buffer.write(plist_bytes(build(base_of(a[1]), a[1:])))
    elif a[:1] == ["calendar"] and len(a) == 2:
        print(json.dumps(calendar(a[1])))
    elif a == ["outside"]:
        for u in outside_units():
            print(u)
    else:
        print(__doc__); return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Unsupported as e:
        sys.exit(f"launchd.py: {e}")
