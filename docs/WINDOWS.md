# Jarvis for Windows

Jarvis for Windows runs the same kit scripts as Omarchy and the Mac, in Git Bash, with small Windows stand-ins for the
few Linux commands they use, and Task Scheduler in place of systemd. So far: the **core** module (Claude jobs, the
morning brief, Needs You, the scheduled jobs, the voice through Windows' own speech) and the **agents** module (one
Claude Code session per product repo, your main Jarvis session, and every Claude Code session on the PC listed with
what it's doing), the **work** module (night shift, backlog and autopilot, PR watcher and reviewer, report fixer,
the meeting guard) and the opt-in **self** module (the window timeline and the weekly report). The desktop module is
Hyprland's and isn't for Windows. What each script does on Windows, and what comes in later slices, is in
[WINDOWS-CAPABILITIES.md](WINDOWS-CAPABILITIES.md).

## What you need

- Windows 10 (1809) or newer, or Windows 11
- Git for Windows (its Git Bash runs Jarvis), Python 3.9+, jq; the GitHub CLI is optional
- Claude Code, signed in (`irm https://claude.ai/install.ps1 | iex`, then `claude` once)

`install-windows.ps1` installs the first three with winget, for your user only, without admin rights.

## Install

In PowerShell, from the kit folder:

```powershell
.\install-windows.ps1 -Check
```

says what's missing and changes nothing.

```powershell
.\install-windows.ps1 -DryRun
```

says what it would install, then runs `install.sh --dry-run` (changes nothing).

```powershell
.\install-windows.ps1
```

installs what's missing, then runs `install.sh` in Git Bash. Anything after `--` goes to install.sh
(`-- --yes --name Sam`). Later updates and changes run from Git Bash as on Linux: `./install.sh`, `jarvis-kit doctor`.

To try it without touching your own setup:

```powershell
.\install-windows.ps1 -SandboxHome C:\temp\jarvis-try
```

installs Jarvis's files into that folder instead of your home. No scheduled task is made and your own `~/.claude` is
not touched; the tasks Jarvis would have made are written to `<folder>\.local\state\jarvis\windows\tasks\` instead.
Any HOME that isn't your Windows profile behaves this way, so the tests can never register a task.

## What the installer changes

| Where | What |
|---|---|
| `~/.local/bin/` | the kit's commands (`jarvis-do`, `jarvis-brief`, `jtask`, `say`, ...); their first line runs them through Git Bash (`jrun`) or Python (`jrun-py`) |
| `~/.local/share/jarvis/windows/` | the stand-ins (`shims/`), `wintasks.py` (the Task Scheduler side), `notify.py` (toasts), `env.sh` |
| `~/.local/share/jarvis/mac/claude-hooks.py` | shared with the Mac: adds and removes Jarvis's Claude Code hooks |
| `~/.config/jarvis/` | `kit.env` (with `JARVIS_OS=windows`), `windows-python`, `windows-path`, your settings |
| `~/.config/systemd/user/` | the kit's unit files: Jarvis reads its schedules from them |
| `~/.claude/settings.json` | Jarvis's hooks (permission requests and finished sessions go to Needs You); everything else in it stays |
| `~/.claude/CLAUDE.md` | one line linking the kit's rules |
| Task Scheduler, folder `\Jarvis\` | one task per scheduled job, for your user only, without admin rights; nothing runs at boot before you log in |

Every file is in the install manifest, with a backup of anything it replaced. `jarvis-kit uninstall` deletes the
tasks, takes the hooks out of `settings.json`, removes the files and puts the backups back.

## How it works

- **Git Bash.** The kit's scripts are bash and run unchanged. `.gitattributes` keeps them with Unix line endings,
  whatever Git's `autocrlf` says (with Windows line endings no script would run).
- **Stand-ins** (`~/.local/share/jarvis/windows/shims/`, first on PATH): `systemctl`, `systemd-run`, `setsid`,
  `flock`, `ps`, `pgrep`, `pkill`, `notify-send`, `python3`, `uuidgen`, `xdg-open`, `wl-copy`, `wl-paste`. Each does
  the part the kit uses, with the same options and exit codes.
- **Python.** `python3` in Git Bash is the Microsoft Store's placeholder, so the stand-in finds a real Python (saved
  in `~/.config/jarvis/windows-python`). Two Windows differences are fixed for every Jarvis Python script
  (`py/sitecustomize.py`): `os.kill(pid, 0)`, the usual "is it still running" check, would *end* the process on
  Windows, so it only asks; and a script starting with `#!/bin/bash` can be run directly.
- **Your home.** Windows Python finds your home from `USERPROFILE`, not `HOME`; Jarvis sets one from the other, so a
  test HOME really is separate from your own.

### Claude Code sessions and terminals

- **Sessions.** Jarvis's Claude Code hooks (from Jarvis for Mac) write what each session is doing to
  `~/.local/state/jarvis/sessions/`. `jarvis-sessions` lists them (working, needs you, done), and Needs You shows the
  ones waiting on you. Claude Code on Windows is a Windows program, so its process id is a Windows one: the `ps`
  stand-in looks such numbers up with Windows (`winproc.py`), and a session drops off the list once its process ends.
- **Terminals.** `jarvis-term` opens agent sessions and your main Jarvis session in **Windows Terminal** (or Git
  Bash's own window, mintty; `JARVIS_TERMINAL=wt|mintty` in kit.env), running in Git Bash with Jarvis's PATH.
  `jarvis-sessions open <id>` brings a session's window forward by its title, or resumes a closed one in a new window.
- **Sending a message to a session** (`jarvis-session send`, `jarvis-sessions send`, `jarvis-term send`) types it
  into the session's own terminal window, with the Mac's rules: exactly one terminal window may carry the session's
  name (none or two: nothing is typed); it is brought forward, and only if that same window is then in front is the
  text typed (as Unicode key presses, so nothing in it acts as a shortcut) and Return pressed. Otherwise the text
  goes on the clipboard for you to paste. A session waiting on a question or a permission is never typed into.
  Windows Terminal names a window after its tab in front, so a session in a background tab isn't found.

### The work module on Windows

- **Meeting guard** (`jarvis-meetings`): a live call is an app using the microphone, from Windows' own privacy
  records (the ones behind the microphone icon in the taskbar); music is paused through Windows' media controls, and
  only players that are playing (a paused one is never started). The heads-up's Join opens your default browser.
- Everything else (night shift, backlog, autopilot, PR watcher and reviewer, report fixer, metrics review, release
  merger, SEO and parity checks, the watcher) is the same scripts, on Task Scheduler.
- The `omarchy` commands the scripts call (open a browser, read a report, a small text box, lock, the media keys)
  have Windows stand-ins.

### The self module on Windows

`jarvis-self-timeline` looks at the window in front and your last input once a second and writes the same timeline
as on Omarchy (programs instead of window classes, locked screen counts as idle), so `jarvis-self-report` works
unchanged. Terminal titles that look like a command line are cut to the program's name. Nothing leaves the PC.

### Schedules: systemd units to Task Scheduler

`systemctl --user enable jarvis-eod.timer` turns the unit into a task `\Jarvis\jarvis-eod`, which runs
`pythonw wintasks.py run jarvis-eod` (no window). The runner reads the `.service`, runs it in Git Bash with its
`Environment=`, restarts it per `Restart=`, and logs to `~/.local/state/jarvis/logs/jarvis-eod.log`.

| systemd | Task Scheduler |
|---|---|
| `OnCalendar=Mon..Fri 18:00` | a weekly trigger, Monday to Friday, 18:00 |
| `OnCalendar=*-*-* 09:00,14:00` | a daily trigger per time (at most 48) |
| `OnCalendar=*:0/5` | a daily trigger repeating every 5 minutes |
| `OnBootSec=`, `OnStartupSec=` | at logon, after that delay |
| `OnUnitActiveSec=30min` | at logon, repeating every 30 minutes |
| `Persistent=true` | run a missed start when the PC is back |
| `RandomizedDelaySec=` | random delay |
| `TimeoutStartSec=` | execution time limit |
| a `.path` unit | its own task `<name>-watch`, at logon, that checks the paths every 3 seconds |
| an enabled `.service` (no timer) | at logon |

`systemctl --user list-timers`, `is-active`, `status`, `start`, `stop` and `restart` work as on Linux, from
Task Scheduler and the runner's own records. `systemd-run --on-active=` (a job later) runs detached.

## Tests

In Git Bash, from the kit folder:

```bash
bash tests/windows.sh
```

installs into a throwaway HOME (no task registered, your own `~/.claude` checked unchanged at the end) and checks the
install, `PARITY.tsv` against the skip list, every stand-in, all of the kit's timers and paths turned into tasks, the
runner (start, stop, restart, later), Needs You and approvals, the jobs and the morning brief with a pretend Claude,
and uninstall. `JQ_DIR=<folder>` points it at a jq that isn't on PATH; with no jq the job and brief checks are skipped.

### Not run yet

Part 7 of `tests/windows.sh` (Claude jobs with `jarvis-do` and `jarvis-jobs`, the morning brief, `jarvis-ctl`
pause and resume, `jtask`) and the `jarvis-agent list` and `open` checks of part 6b are written but haven't run on
Windows: the PC it was built on has no jq. Run it with jq on
PATH, or `JQ_DIR=<folder with jq.exe>`. Until then those scripts count as untested on Windows (`PARITY.tsv` says so
script by script).

### What only a real install shows

The tests never register a task, show a toast or speak. After a real install, check once:

1. `schtasks /Query /TN \Jarvis\ /FO LIST` lists the tasks, and Task Scheduler accepted each one
   (`~/.local/state/jarvis/windows/tasks/schtasks.log` has no errors).
2. `systemctl --user start jarvis-trust.service` runs, and `systemctl --user status jarvis-trust.service` says so.
3. `notify-send -a Jarvis "Hello" "from Jarvis"` shows a Windows notification.
4. `say "Good evening, sir."` speaks.
5. `jarvis-do "say hello in one line"` runs a real Claude job; `jarvis-jobs` lists it.
6. A Claude Code session that asks permission shows in `jarvis-needs` and `jarvis-sessions`.
7. `jarvis-session` opens your main Jarvis session in Windows Terminal; `jarvis-term focus Jarvis` brings it back
   in front; `jarvis-session send "hello"` types into it.
8. During a call (Zoom, Meet in a browser), `jarvis-meetings watch` pauses music once and keeps Jarvis quiet.
9. With the self module: after a few hours, `jarvis-self-report` shows where your time went.

## Not on Windows yet

The Discord drivers; the voice path (talk key, wake word, Kokoro); the HUD; Jarvis Chat; window
control. [WINDOWS-CAPABILITIES.md](WINDOWS-CAPABILITIES.md) has the list and the plan.
