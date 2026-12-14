# Jarvis for Windows

Jarvis for Windows runs the same kit scripts as Omarchy and the Mac, in Git Bash, with small Windows stand-ins for the
few Linux commands they use, and Task Scheduler in place of systemd. So far: the **core** module (Claude jobs, the
morning brief, Needs You, the scheduled jobs, and the voice: hold a key to talk, Jarvis answers aloud) and the **agents** module (one
Claude Code session per product repo, your main Jarvis session, and every Claude Code session on the PC listed with
what it's doing), the **work** module (night shift, backlog and autopilot, PR watcher and reviewer, report fixer,
the meeting guard) and the opt-in **self** module (the window timeline and the weekly report). The desktop module is
Hyprland's and isn't for Windows. What each script does on Windows, and what comes in later slices, is in
[WINDOWS-CAPABILITIES.md](WINDOWS-CAPABILITIES.md).

## Install in 5 minutes

1. Get the kit: `git clone https://github.com/Revenue-Precision/jarvis-kit.git` (the repository is private: your
   GitHub account needs access), then `git checkout windows` in it.
2. In PowerShell, in that folder: `powershell -ExecutionPolicy Bypass -File .\install-windows.ps1`. It adds Git, Python
   and jq if they're missing (winget, no admin rights), then asks a few questions in Git Bash. Say yes to Jarvis Chat:
   the window comes ready-made (a 40 MB download from the kit's `windows-v1` prerelease, checked against its SHA-256),
   no Qt needed. The download uses the GitHub CLI's sign-in (`gh auth login`) since the repository is private.
3. Install Claude Code and sign in, if you haven't: `irm https://claude.ai/install.ps1 | iex`, then `claude` once.
4. Open **Jarvis Chat** from the Start menu. The first start may show SmartScreen (the .exe isn't signed yet): More
   info, Run anyway.
5. Check it: `jarvis-kit doctor` in Git Bash.

Speech to text stays off until you ask for it: `jarvis-kit setup-stt` downloads it on your PC (about 157 MB, see
"The voice on Windows"). The rest of this page is the long version.

## What you need

- Windows 10 (1809) or newer, or Windows 11
- Git for Windows (its Git Bash runs Jarvis), Python 3.9+, jq; the GitHub CLI is optional
- Claude Code, signed in (`irm https://claude.ai/install.ps1 | iex`, then `claude` once)

`install-windows.ps1` installs the first three with winget, for your user only, without admin rights. With no winget
(Windows Sandbox, some company PCs) it downloads jq from its GitHub release, checked against the published SHA-256;
Git and Python then have to be there already.

**First time? Use a throwaway Windows.** [FIRST-10-MINUTES-WINDOWS.md](FIRST-10-MINUTES-WINDOWS.md) walks through it:
`bash tests/windows-sandbox.sh` writes a Windows Sandbox file with the kit, Git and Python lent read-only; double-click
it and install inside. Nothing in it reaches your own setup, and closing it wipes it.

## Install

In PowerShell, from the kit folder. A fresh Windows may refuse to run scripts; then start each of these as
`powershell -ExecutionPolicy Bypass -File .\install-windows.ps1 ...` (that allows this one run, nothing else).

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

## Check it: `jarvis-kit doctor`

In Git Bash. On Windows it checks: the commands each module needs (Git Bash, Python, jq, Claude Code, Task
Scheduler); every installed file; the real Python remembered (not the Store placeholder); the scripts' line endings
and launchers; Claude Code installed and signed in, and findable from Task Scheduler's shorter PATH; the GitHub CLI's
sign-in; Jarvis's hooks in `~/.claude/settings.json`; every enabled job's task in Task Scheduler; the keys (none taken
by another program); speech to text and Jarvis's voice; mute and privacy. It ends with a numbered list of fixes.
`jarvis-kit doctor --summary` prints only that list.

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
| `~/.local/share/jarvis/mac/claude-hooks.py` | shared with the Mac: adds and removes Jarvis's Claude Code hooks (not installed when other tools' hooks are left alone) |
| `~/.config/jarvis/` | `kit.env` (with `JARVIS_OS=windows`; `JARVIS_CHROMIUM` = the agents' browser, Chrome if installed, else Edge), `windows-python`, `windows-path`, your settings |
| `~/.config/systemd/user/` | the kit's unit files: Jarvis reads its schedules from them |
| `~/.claude/settings.json` | Jarvis's hooks (permission requests and finished sessions go to Needs You); everything else in it stays. Not on a PC with other tools' hooks (below) |
| `~/.claude/CLAUDE.md` | one line linking the kit's rules. Not on a PC with a CLAUDE.md of your own (below) |
| Task Scheduler, folder `\Jarvis\` | one task per scheduled job, for your user only, without admin rights; nothing runs at boot before you log in. A task Jarvis didn't make is never replaced |

### Next to another Claude Code setup

A PC whose `~/.claude/settings.json` already has other tools' hooks, or that has its own `~/.claude/CLAUDE.md`, is
someone's working setup. There the installer:

- leaves `settings.json` and `CLAUDE.md` exactly as they are (byte for byte). `--allow-claude-hooks` and
  `--allow-claude-md` (`-AllowClaudeHooks`, `-AllowClaudeMd`) add Jarvis's entries anyway: only those, the file keeps
  its own form (indent, CRLF, letters as they are), and an exact copy is kept in `~/.local/share/jarvis-kit/pristine/`;
- runs Jarvis's own Claude calls without your settings files (`kit.env` `JARVIS_CLAUDE_ISOLATE=1`: `jarvis-claude`
  adds `--setting-sources ""`), so the other tools' hooks never fire for Jarvis's work. Your sign-in still works;
- switches on only the talk key. The timed jobs (morning brief, day wrap, afternoon, meetings, the night job) each
  start Claude on their own; `--allow-background-jobs` switches them on;
- refuses to replace any file in your home that Jarvis didn't put there (`--allow-replace`: backed up first, put back
  on uninstall).

Without Jarvis's hooks, the Needs-you list doesn't show your Claude Code sessions; everything else works. On Windows
Jarvis's hooks do nothing on a PC without Jarvis, so a `settings.json` copied to another PC stays harmless.

`install-windows.ps1 -DryRun` (or `./install.sh --dry-run`) prints what it would do on your real home and changes
nothing: with the allow flags, the exact change to both files as a diff.

Every file is in the install manifest, with a backup of anything it replaced. `jarvis-kit uninstall`:

- deletes every task Jarvis registered, from its own records (also jobs switched on after the install), stops the runs
  in progress, and removes the `\Jarvis\` folder in Task Scheduler once it is empty. A task Jarvis has no record of
  is never touched;
- puts `settings.json` and `CLAUDE.md` back byte for byte when nothing else changed them since Jarvis did; if
  something did, it takes out only Jarvis's hooks and rules line and keeps the rest, CRLF lines too (and deletes either
  file if the installer made it and nothing else is in it now);
- removes every installed file and the folders that held only them, and puts the backups back.

Your data (tasks, jobs, briefs, logs, what Jarvis said) is kept. `jarvis-kit uninstall --purge` deletes that too, and
the kit's own records and backups: on a test or throwaway machine, nothing of Jarvis is left in your home but your
briefs folder and repos. The tools `install-windows.ps1` added (Git, Python, jq, the GitHub CLI) stay; `winget
uninstall` removes them.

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

### The voice on Windows

| Key (default) | What it does |
|---|---|
| Win+Alt+V, held | talk; let go and Jarvis acts on it. A quick tap keeps listening until the next tap |
| Win+Alt+. | stop Jarvis talking; throws away a recording in progress (`jarvis-dismiss`) |
| Win+Alt+H | mute or unmute Jarvis's voice (`say-toggle`) |
| Win+Alt+P | Jarvis's microphone off or on (`jarvis-privacy`) |

The keys come from `jarvis-talkkey`, a task at logon. It registers only those four keys with Windows and reads no
other keys. Change one in `~/.config/jarvis/kit.env`, e.g. `JARVIS_WIN_KEY_TALK="ctrl+alt+space"`
(`jarvis-talkkey keys` shows them); a key another program holds is written to
`~/.local/state/jarvis/windows/talkkey.log` and shown once.

- **Recording**: Windows' own audio input (waveIn), only while the talk key is down. Nothing listens all the time:
  there is no wake word on Windows yet. With the privacy switch off, the talk key opens nothing.
- **Speech to text**: whisper.cpp on this PC, like the Mac. `jarvis-kit setup-stt` downloads whisper.cpp's own
  Windows build (about 9 MB) and the base model (about 148 MB) into `~/.local/share/jarvis/whisper`, each checked
  against its published SHA-256. Without it, Windows' own speech recognition is tried, if this Windows has one
  (weaker); without either, Jarvis says how to set it up.
- **What Jarvis can do by voice**: `jarvis-win`: open an app by its Start menu name, a website or a file; list,
  focus, minimize, maximize windows; volume, media keys, lock. Jobs go to `jarvis-do`, sessions to `jarvis-term`.
  It never closes, deletes or sends anything.
- **Jarvis's own voice**: Windows' built-in voice until `jarvis-kit setup-voice` downloads Kokoro (a Python venv
  and about 350 MB of model), as on the Mac.
- Each step shows as a notification (Listening…, then the answer). The island and tray come in a later slice;
  `jarvis-hud` already writes what Jarvis is doing for them.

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
the voice with a pretend key, microphone and whisper.cpp, `jarvis-kit doctor`, the Windows Sandbox file, and
uninstall (every installed file gone, a task switched on later deleted too, the Claude Code files cleaned),
`uninstall --purge` (nothing left in a fresh HOME), and an install next to another Claude Code setup (both files left
byte for byte, Jarvis's Claude runs isolated, only the talk key, a dry run that writes nothing, the allow flags, exact
restore, a foreign file refused). `JQ_DIR=<folder>` points it at a jq that isn't on PATH; with no jq the job and brief checks are skipped.

### Not run yet

Part 7 of `tests/windows.sh` (Claude jobs with `jarvis-do` and `jarvis-jobs`, the morning brief, `jarvis-ctl`
pause and resume, `jtask`) and the `jarvis-agent list` and `open` checks of part 6b are written but haven't run on
Windows: the PC it was built on has no jq. Run it with jq on
PATH, or `JQ_DIR=<folder with jq.exe>`. Until then those scripts count as untested on Windows (`PARITY.tsv` says so
script by script). The same goes for the last voice check of part 6e: a spoken command sent to the quick brain (a
pretend Claude) and its answer spoken.

The voice itself has only run with pretend parts: no key was pressed, no microphone opened, nothing was heard or
transcribed by a real whisper.cpp, Kokoro or Windows' speech recognition. Those are the real-install checks 10 to 13.

### What only a real install shows

The tests never register a task, show a toast or speak, and `install-windows.ps1` itself has not run yet (PowerShell
runs were blocked on the PC it was built on): the first real install is its first run. Do it in a throwaway Windows
(above), then check once:

0. `jarvis-kit doctor` ends with no fixes left (or only optional ones).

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
10. `jarvis-talkkey.log` lists the four keys (none taken by another program).
11. After `jarvis-kit setup-stt`: hold Win+Alt+V, say "open Notepad", let go: Notepad opens and Jarvis says so.
12. Win+Alt+P, then the talk key: nothing records; Win+Alt+P again turns it back on.
13. After `jarvis-kit setup-voice`: `say "Good evening, sir."` speaks in Kokoro's voice; Win+Alt+. cuts it off.
14. `jarvis-kit uninstall --purge`: Task Scheduler has no Jarvis folder left; `~/.claude/settings.json` has no Jarvis
    hooks; nothing of Jarvis is left in your home.
15. On a PC with another Claude Code setup: `install-windows.ps1 -DryRun` first; after the install, the checksums of
    `~/.claude/settings.json` and `CLAUDE.md` are unchanged, and a `jarvis-do` job doesn't show up in the other tools'
    hook logs (`--setting-sources ""` really keeps them out).

## Jarvis Chat (the window)

The chat window from Omarchy and the Mac, with the Mac's design: the sidebar, the palette (Ctrl+K) and Settings in a
window of its own (Ctrl+,), with Windows' keys and your accent colour. The ready-made window on the `windows-v1`
prerelease was built before this and still has the older look until a new one is published; a PC with Qt builds the
new one from the sources. `JARVIS_CHAT_LOOK=classic` keeps the older look. The installer offers it; later, in Git Bash:

```
jarvis-kit apps
```

On a PC without Qt it downloads the ready-made window (Jarvis Chat 0.5, a 40 MB zip on the kit's `windows-v1`
prerelease), checks it against the SHA-256 in `bin/jarvis-kit` and refuses anything else. The repository is private,
so the download goes through the GitHub CLI's sign-in (`gh auth login` first). A zip you already have:
`JARVIS_CHAT_ZIP=<path> jarvis-kit apps` (checked the same way). With Qt 6 for MinGW and Qt's MinGW on the PC (about
1.5 GB: Qt's online installer from qt.io, Qt 6.10 > MinGW 64-bit and Developer and Designer Tools > MinGW 13.1, or
`pip install aqtinstall` and the two `aqt` lines `bin/build-windows --check` prints), it builds the window from the
sources instead (a minute or two).

Either way it lands in `%LOCALAPPDATA%\Programs\Jarvis Chat` with "Jarvis Chat" in the Start menu. The first start may
show SmartScreen (the .exe isn't signed): More info, Run anyway. `jarvis-kit apps` again after a kit update fetches a
newer prerelease, or rebuilds when the sources changed (with Qt). Uninstalling the kit leaves the window, like an app on
the Mac; delete that folder and its Start-menu entry to remove it. What it does differently on Windows:
[WINDOWS-CAPABILITIES.md](WINDOWS-CAPABILITIES.md), "Jarvis Chat on Windows".

## Not on Windows yet

The Discord drivers; the wake word and gestures; the HUD's island and tray; look-at-this, focus,
nudge and return. [WINDOWS-CAPABILITIES.md](WINDOWS-CAPABILITIES.md) has the list and the plan.
