# What Jarvis for Windows can do

Where every part of Jarvis stands on Windows: what runs as it is, what has a Windows version, what is left out, and
what comes in a later slice. Script by script, the same list is `modules/windows/PARITY.tsv`, and `tests/windows.sh`
fails if the two drift apart. Install steps are in [WINDOWS.md](WINDOWS.md).

**How sure this is.** Built and tested on Windows 11 (Git Bash, Python 3.12) with `tests/windows.sh`: a throwaway
HOME, a pretend Claude, no task registered, no toast shown, nothing spoken, no window opened and your clipboard left
alone. "Tested" below means that suite ran it and it passed (84 checks on 03/12/2026). The job, brief and
`jarvis-agent` checks need jq, which that PC didn't have, so they are written but haven't run yet.
What only a real install shows is the checklist at the end of [WINDOWS.md](WINDOWS.md).

## Now: the core (slice 1), agents and sessions (2), work and self (3), the voice (4)

### Runs as it is (shared)

The same bash scripts as on Omarchy and the Mac, through the Windows stand-ins.

| What | Notes |
|---|---|
| Claude jobs: `jarvis-do`, `jarvis-jobs`, `jarvis-claude` | a background job, its record, report, notification and spoken line; the agent-slot lock through the `flock` stand-in (tested). The job run itself: test written, not run yet (the test PC has no jq) |
| The morning brief: `morning-brief`, `jarvis-brief`, `brief-watch` | the brief opens as a page in your browser (tested); `brief-watch` runs at logon and knows when the screen is locked. The brief with a pretend Claude: test written, not run yet (no jq) |
| Needs You: `jarvis-needs`, `jarvis-approve`, notification buttons | tested; shared with the Mac module (`BORROW`) |
| Claude Code hooks: permission requests and finished sessions to Needs You | installed and removed by the Mac's `claude-hooks.py`; tested in a test HOME's settings |
| Scheduled jobs: `jarvis-eod`, `jarvis-afternoon`, `jarvis-trust`, the weekly ones | Task Scheduler tasks, turned from the unit files; all 20 of the kit's timers and paths tested |
| `jtask`, `jarvis-log`, `jarvis-ctl pause/resume`, `jarvis-ask`, `jarvis-tell`, `jarvis-stats`, `jarvis-insights`, `jarvis-said`, `jarvis-whereami` | shared; `jarvis-whereami` has no window history until window tracking comes |
| `jarvis` | no Jarvis Chat yet: opens Claude Code in `~/Work` in the terminal |
| Claude Code sessions: `jarvis-sessions` (from Jarvis for Mac) | tested: a session's state from the hooks, live while its claude process runs (a Windows process id), shown in Needs You; a closed one resumes in a new terminal |
| Work: night shift, backlog, autopilot, PR watcher and reviewer, report fixer, metrics review, release merger, SEO and parity checks, the watcher | the same scripts on Task Scheduler (installed and checked against PARITY.tsv; their Claude runs need jq, like the jobs) |
| Self: `jarvis-self-report`, `jarvis-personal`, `jarvis-autonomy-report` | the same scripts; the report reads the Windows timeline (Windows program names added) |
| `voice-command`, `jarvis-hud` | `voice-command` runs as on Omarchy with the Windows part sourced (one-line seam next to the Mac's); `jarvis-hud` writes what Jarvis is doing for the island to come. A spoken command through a pretend Claude: test written, not run yet (no jq) |
| Agents: `jarvis-agent`, `jarvis-recent` | `open` goes through `jarvis-term` and `jarvis-sessions` (tested); `jarvis-agent list` and `open`: test written, not run yet (no jq) |

### A Windows version (ported)

| Linux / Mac | Windows |
|---|---|
| systemd (`systemctl --user`, `systemd-run`) | Task Scheduler, folder `\Jarvis\`, for your user only; a runner for `Restart=` and logs (`wintasks.py`) |
| `notify-send` (mako, or the Mac's notifications) | a Windows toast (PowerShell, WinRT); buttons answered through Needs You |
| `say` (Kokoro or the Mac's voice) | Kokoro after `jarvis-kit setup-voice` (played with Python's winsound), else Windows' own voice (System.Speech); `say-stop`, `say-mute`, `say-toggle` (the Kokoro path tested with a pretend Kokoro; nothing heard yet) |
| the talk key, stop, mute and privacy keys (Hyprland binds; Hammerspoon on a Mac) | `jarvis-talkkey`, a task at logon: Win+Alt+V held to talk, Win+Alt+. stop, Win+Alt+H mute, Win+Alt+P privacy; registers only its own keys (tested with pretend key presses: hold, tap-tap, privacy) |
| recording (`pw-record`; sox on a Mac) | `winrec.py`, Windows' own waveIn, stopped by a file so the last word is kept (tested with a pretend microphone) |
| speech to text (Superwhisper; whisper.cpp or `hear` on a Mac) | whisper.cpp's Windows build and model from `jarvis-kit setup-stt` (pinned, SHA-256 checked), else Windows' own speech recognition (`winstt.py`); tested with a pretend whisper.cpp |
| the quick brain's desktop commands (`hyprctl`, `omarchy`; `jarvis-mac` on a Mac) | `jarvis-win`: open apps from the Start menu, websites and files; windows; volume, media keys, lock (tested; nothing opened or changed). The Windows prompt and allowed commands: `windows/voice.sh`, sourced by `voice-command` |
| `jarvis-dismiss`, `jarvis-privacy` | the stop key throws a recording away; privacy off = the talk key opens nothing (no wake word to stop on Windows) (tested) |
| `jarvis-locked` (hyprlock, or the Mac's screen lock) | locked while `LogonUI.exe` runs |
| `mdview` (a Chromium app window) | an HTML page in your default browser (cmark-gfm or Python's markdown if present) |
| `flock`, `ps`, `pgrep`, `pkill`, `setsid`, `uuidgen`, `xdg-open`, `wl-copy`, `wl-paste` | small stand-ins with the options the kit uses; `ps -p` also reads Windows processes (claude.exe) |
| `jarvis-term` (Ghostty, iTerm or Terminal on a Mac; Ghostty classes on Omarchy) | Windows Terminal, or Git Bash's mintty; finds a window by its title (tested: launcher, resume, "not found") |
| typing into a session (`jarvis-sessions send`; Terminal's tab by tty on a Mac) | `jarvis-term send`: the one terminal window with the session's name, brought forward and checked, then Unicode key presses (tested with pretend windows: one match types, none or two type nothing) |
| the meeting guard's call check and music pause (PipeWire and MPRIS; the Mac's mic flag and AppleScript) | Windows' microphone privacy records; Windows' media controls, playing players only (tested with a pretend mic) |
| `jarvis-self-timeline` (Hyprland's event socket) | the window in front and the last input, once a second; same file format (tested with a pretend window) |
| `omarchy`, `omarchy-launch-browser`, `omarchy-menu-input`, `omarchy-shell` | browser, report reader, text box, lock and media keys on Windows (tested; nothing opened or locked) |
| `jarvis-session` (your main Jarvis session) | the Mac's, with the Windows clipboard and Ctrl+V (tested: send with no session open) |

### Never on Windows (skipped)

Omarchy and Hyprland only: the HUD bar, `jtask-menu` (a bar widget), the gestures, the crash fixer (systemd's journal),
the Hyprland key bindings, Omarchy's voice shortcuts (`~/.config/voice-command`), `jarvis-self-timeline` (Hyprland window timeline), and the Discord drivers
(`jarvis-discord`, `jarvis-reply`, skipped on the Mac too). The kit's self-update timer is held back too: it pulls
`main`, which has no Windows support yet.

## Later slices

| Slice | What | How on Windows |
|---|---|---|
| 5 (now) | Installable end to end: `jarvis-kit doctor` on Windows, an uninstall that leaves nothing (`--purge`), a Windows Sandbox file for the first real install | done in the sandbox HOME tests; the first real install (in a Sandbox or VM, then Tommy's) is the checklist in WINDOWS.md |
| 3b | Do Not Disturb while in a meeting | Windows has no public switch for Focus; today Jarvis only goes quiet itself |
| 4b | Wake word ("Hey Jarvis") | openWakeWord in a Windows venv, the same `wake.py` with the waveIn recorder |
| 4b | A Windows shortcuts file for the voice (`fast.tsv`: instant commands with no Claude call) | `jarvis-win` lines in place of `hyprctl` |
| 5 | Look at this window (`jarvis-look`), clipboard watcher, `jarvis-focus`, `jarvis-nudge`, `jarvis-return` | Windows screenshot, clipboard listener, window titles and idle time through small PowerShell or Python helpers |
| 5 | A tray icon and island in place of the HUD; media keys (`jarvis-spotify`, `jarvis-yt`); theme | a small tray app |
| 5 | Jarvis Chat on Windows | below |

## Jarvis Chat on Windows: what a Qt build would need

Jarvis Chat (`modules/desktop/apps/jarvis-chat`) is not changed by this branch. A Windows build would need:

1. **Build.** Qt 6 for MSVC (core, gui, network, qml, quick, quickcontrols2) and a `win32 {}` block in
   `jarvis-chat.pro`; `windeployqt` to bundle the Qt libraries; an icon (`.ico`) and version resource; an installer or
   a zip that `install.sh` unpacks into `~/.local/share/jarvis`.
2. **File picker.** The `.pro` uses the macOS panel on a Mac and the D-Bus desktop portal everywhere else; Windows has
   no D-Bus, so it needs the Qt Widgets dialog there (as the Mac's `dialogfilepicker`).
3. **Running the kit's scripts.** `backend.cpp` starts `/bin/bash`, `/bin/zsh`, `/usr/bin/say` and Unix PATH
   entries; on Windows they go through Git Bash (`bash.exe -c`, or the `jrun` launcher) with the kit's
   `env.sh` PATH. The "install Claude Code" button runs the PowerShell installer instead of `install.sh`.
4. **Is the brief still running.** `kit.cpp` uses `pgrep` and `kill(pid, 0)` under `Q_OS_UNIX`; Windows falls back
   to its 20-minute timeout already, or it can ask `OpenProcess` for the process.
5. **Opening a terminal.** `jarvis-term` and the macOS `osascript` paths become Windows Terminal (`wt.exe`) running
   Git Bash.
6. **Theme.** No `hyprctl` and no AppKit: the light/dark setting from the registry (`AppsUseLightTheme`) and the
   accent colour.
7. **Its tests** (`tests/`) on a Windows runner.
