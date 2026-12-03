# What Jarvis for Windows can do

Where every part of Jarvis stands on Windows: what runs as it is, what has a Windows version, what is left out, and
what comes in a later slice. Script by script, the same list is `modules/windows/PARITY.tsv`, and `tests/windows.sh`
fails if the two drift apart. Install steps are in [WINDOWS.md](WINDOWS.md).

**How sure this is.** Built and tested on Windows 11 (Git Bash, Python 3.12) with `tests/windows.sh`: a throwaway
HOME, a pretend Claude, no task registered, no toast shown, nothing spoken, no window opened and your clipboard left
alone. "Tested" below means that suite ran it and it passed (69 checks on 03/12/2026). The job, brief and
`jarvis-agent` checks need jq, which that PC didn't have, so they are written but haven't run yet.
What only a real install shows is the checklist at the end of [WINDOWS.md](WINDOWS.md).

## Now: slice 1 (the core) and slice 2 (agents and sessions)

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
| Agents: `jarvis-agent`, `jarvis-recent` | `open` goes through `jarvis-term` and `jarvis-sessions` (tested); `jarvis-agent list` and `open`: test written, not run yet (no jq) |

### A Windows version (ported)

| Linux / Mac | Windows |
|---|---|
| systemd (`systemctl --user`, `systemd-run`) | Task Scheduler, folder `\Jarvis\`, for your user only; a runner for `Restart=` and logs (`wintasks.py`) |
| `notify-send` (mako, or the Mac's notifications) | a Windows toast (PowerShell, WinRT); buttons answered through Needs You |
| `say` (Kokoro or the Mac's voice) | Windows' own voice (System.Speech) until Kokoro comes to Windows; `say-stop`, `say-mute`, `say-toggle` |
| `jarvis-locked` (hyprlock, or the Mac's screen lock) | locked while `LogonUI.exe` runs |
| `mdview` (a Chromium app window) | an HTML page in your default browser (cmark-gfm or Python's markdown if present) |
| `flock`, `ps`, `pgrep`, `pkill`, `setsid`, `uuidgen`, `xdg-open`, `wl-copy`, `wl-paste` | small stand-ins with the options the kit uses; `ps -p` also reads Windows processes (claude.exe) |
| `jarvis-term` (Ghostty, iTerm or Terminal on a Mac; Ghostty classes on Omarchy) | Windows Terminal, or Git Bash's mintty; finds a window by its title (tested: launcher, resume, "not found") |
| `jarvis-session` (your main Jarvis session) | the Mac's, with the Windows clipboard and Ctrl+V (tested: send with no session open) |

### Never on Windows (skipped)

Omarchy and Hyprland only: the HUD bar, `jtask-menu` (a bar widget), the gestures, the crash fixer (systemd's journal),
the Hyprland key bindings, `jarvis-self-timeline` (Hyprland window timeline), and the Discord drivers
(`jarvis-discord`, `jarvis-reply`, skipped on the Mac too). The kit's self-update timer is held back too: it pulls
`main`, which has no Windows support yet.

## Later slices

| Slice | What | How on Windows |
|---|---|---|
| 2b | Typing a message into a session's terminal (`jarvis-sessions send`) | today the text goes on the clipboard; a later slice types it into the right Windows Terminal tab |
| 2b | A real install on a test PC, then Tommy's | the checklist in WINDOWS.md |
| 3 | The work module (autopilot, night shift, PR review, deploys, reports) | mostly shared scripts; "am I in a call" needs a Windows check |
| 3 | The self module | shared, minus the Hyprland timeline |
| 4 | Voice: talk key, speech to text, `jarvis-dismiss`, `jarvis-privacy` | a global hotkey helper plus whisper.cpp; Kokoro's Windows build for Jarvis's own voice |
| 4 | Look at this window (`jarvis-look`), clipboard watcher, `jarvis-focus`, `jarvis-nudge`, `jarvis-return` | Windows screenshot, clipboard listener, window titles and idle time through small PowerShell or Python helpers |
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
