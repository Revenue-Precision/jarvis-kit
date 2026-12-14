# Jarvis

[Português](../README.md) · **English**

Jarvis is a coordinator for AI agents. It runs on your own computer, connects to the tools you already use and puts
several agents to work at the same time. It is what we use every day at
[Revenue Precision](https://revenueprecision.com): email, meetings, tasks, costs, marketing, grant applications.

It is open source ([MIT](../LICENSE) licence), for any person or company to use. The desktop apps under `modules/desktop/apps/` carry their own LICENSE files.

- **On your computer.** The agents run on your machine, with your Claude account.
- **With your tools.** Email, calendar, Slack, GitHub and whatever else you have connected to Claude.
- **Several agents at once.** It comes with ready-made agents to switch on, and you make your own in one sentence.
- **With your OK.** An agent only sends what you asked it to send. For the rest, it writes the draft and asks.

## Install

You need a paid Claude account (Pro, Max or Team). Pick your computer.

### Mac

macOS 13 or later, Apple Silicon (M1 or newer).

1. Open Terminal (`⌘ Space`, type Terminal, Enter) and run:
   ```sh
   git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit && ./install-mac.sh
   ```
   It takes about half an hour, most of it downloads. If Homebrew is missing, the installer prints the line that
   installs it: run that, then run `./install-mac.sh` again.
2. Answer two questions: your name and, in one line, what you do.
3. The Jarvis window opens. Allow the three things macOS asks for and sign in to Claude, one button for each.
4. Hold `⌃⌥V` and speak, or press `⌃⌥H` and type.

### Windows

Windows 10 (1809) or 11, with [Git for Windows](https://git-scm.com/download/win). No administrator rights needed.

1. Open PowerShell (Windows key, type PowerShell, Enter) and run:
   ```powershell
   git clone -b windows https://github.com/Revenue-Precision/jarvis-kit; cd jarvis-kit; powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
   ```
   Say yes to Jarvis Chat: the window comes ready-made.
2. Install Claude Code and sign in: `irm https://claude.ai/install.ps1 | iex`, then `claude` once.
3. Open **Jarvis Chat** from the Start menu. If SmartScreen appears: More info, then Run anyway.

### Linux

[Omarchy](https://omarchy.org) (Arch with Hyprland). On any other distribution the installer stops and says so.

1. Open a terminal and run:
   ```sh
   git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit && ./install.sh
   ```
2. Answer two questions: your name and, in one line, what you do.
3. Run `claude` and sign in, then `jarvis` to open Jarvis.
4. Hold `SUPER+ALT+V` and speak, or press `SUPER+ALT+J` and type.

## After installing

| To | Run |
|---|---|
| Check everything works | `jarvis doctor` (on Windows: `jarvis-kit doctor` in Git Bash) |
| See your agents | `jarvis agents` |
| Update | `jarvis-kit update` |
| Remove | `jarvis-kit uninstall` |

What to say on day one: [docs/FIRST-10-MINUTES.md](FIRST-10-MINUTES.md)
([on a Mac](FIRST-10-MINUTES-MAC.md)).

Five settings start switched on, each with its own switch in Jarvis Chat › Settings › Advanced › Team: automatic
updates, trust for your work folders, email sent by background jobs, the work module, and the rule that pushes Jarvis
improvements to this repository. `--no-team` at install starts with all of them off. What each one does:
[docs/OUTSIDE-INSTALL.md](OUTSIDE-INSTALL.md).

## More

- Full guides: [Mac](MAC.md) · [Linux](START-HERE.md) · Windows (`docs/WINDOWS.md` on the `windows` branch)
- Modules, settings, updates and the layout of this repository: [docs/REFERENCE.md](REFERENCE.md)
- Contributing: [CONTRIBUTING.en.md](CONTRIBUTING.en.md) · [questions and ideas](https://github.com/Revenue-Precision/jarvis-kit/discussions)
- What changed: [CHANGELOG.md](../CHANGELOG.md)
- Website: [jarvis-kit.com](https://jarvis-kit.com)

Built and powered by [Revenue Precision](https://revenueprecision.com).
