# Start here (coming from a Mac)

This guide is for anyone setting up Jarvis who is used to macOS. Read it once before you run the installer.

## 0. Your machine

Jarvis runs on **Omarchy** (Arch Linux), not on macOS or Windows. On a Windows PC laptop:
- **Install Omarchy on the laptop itself** from a USB stick: see omarchy.org. It can replace Windows, or sit next to it if you choose your boot drive at start-up.
- It doesn't work inside Windows (WSL) or in a virtual machine. The voice, the on-screen display and window control all need Omarchy to be the real desktop.
- Back up anything you need from Windows first.

Your install starts **empty and yours**: a persona with sections to fill in, no agents, and your own name and voice. Nobody else's settings come with it.

## 1. What you're installing

Jarvis isn't an app. **It's part of your operating system.** On this laptop it can:

- run any command you could run in a terminal;
- read and edit any file in your home folder;
- open, move and close windows, and press keys;
- use the camera and microphone (only if you switch those features on);
- start Claude agents that work on code by themselves.

There's no sandbox between Jarvis and your computer the way there is on a Mac, where apps have to ask for permission. That's the point: you say "tidy my desktop" or "get the PDM agent to fix the login bug" and it just does it. It also means **you're responsible for what you ask it to do**. Keep anything you wouldn't hand to a new colleague off this machine.

The safety switches:

| You want to... | Do this |
|---|---|
| Stop every Claude call Jarvis makes, now | `jarvis-ctl pause` (later `jarvis-ctl resume`) |
| Stop it talking | `SUPER + .` or `SUPER + SHIFT + M` (mutes it) |
| Turn camera and mic listening off | `SUPER + SHIFT + P` |
| Remove the whole kit | `jarvis-kit uninstall` (restores every file it replaced) |

Agents work in their own copies of a repo (git worktrees) and open pull requests into `dev`. They never merge or deploy. A person always does that.

## 2. Mac → Omarchy cheat sheet

Omarchy is Arch Linux with the Hyprland window manager. Windows tile next to each other by default instead of overlapping. The **Super** key (the Windows/⌘ key) does what ⌘ does on a Mac for the system. Apps still use **Ctrl** for copy and paste.

| On a Mac | Here |
|---|---|
| Spotlight (⌘ Space) | Tap `SUPER` (or `SUPER + SPACE`) for the Omarchy menu: apps, settings, everything |
| See every shortcut | `SUPER + K` |
| Terminal | `SUPER + RETURN` |
| ⌘ Q / close a window | `SUPER + W` |
| ⌘ Tab | `ALT + TAB` (with live previews, from the desktop module) |
| Mission Control / Spaces | Workspaces: `SUPER + 1…9`; move a window there with `SUPER + SHIFT + 1…9` |
| Copy / paste | `Ctrl + C` / `Ctrl + V` in apps (`Ctrl + Shift + C/V` in the terminal); clipboard history `SUPER + V` |
| Screenshot | `PRINT` or `SUPER + SHIFT + S` |
| System Settings | `SUPER + ESCAPE` (system menu), or ask Jarvis |
| Floating windows like a Mac | `SUPER + T` toggles a window between floating and tiled |
| Homebrew / App Store | `omarchy pkg add <name>`, or ask Jarvis to install it |

## 3. You can change everything

There are no hidden preferences. **Every setting is a text file in your home folder**, and Jarvis can edit them for you. The easiest way to customise anything is to say it: "make the gaps smaller", "change the theme to something blue", "make SUPER+E open the file manager", "call me Fil and use a British voice".

If you'd rather edit by hand, this is where things live:

| What | Where |
|---|---|
| Your name, voice, modules, work settings | `~/.config/jarvis/kit.env`, then run `jarvis-kit render` |
| Jarvis's personality and rules | `~/.config/jarvis/persona.md` |
| Words speech-to-text gets wrong | `~/.config/jarvis/names.md` |
| Voice shortcuts ("open X" → command) | `~/.config/voice-command/shortcuts.md` and `fast.tsv` |
| Your agents (one per product repo) | `~/.config/jarvis/agents.json` |
| Keyboard shortcuts | `~/.config/hypr/bindings.lua` (yours) and `~/.config/hypr/jarvis-kit.lua` (Jarvis keys) |
| Monitors, gaps, animations, look | `~/.config/hypr/*.lua` |
| Top bar and widgets | `~/.config/omarchy/shell.json` |
| Theme and wallpaper | `SUPER + CTRL + T`, or `omarchy theme set <name>` |
| The HUD and bar panel | `~/.config/omarchy/plugins/jarviskit.hud` and `jarviskit.panel` (QML) |
| Scripts | `~/.local/bin/` (plain shell and Python: open them, change them) |
| Scheduled things (brief, day wrap, night shift) | `systemctl --user list-timers` |

Nothing breaks permanently. The installer backs up every file it replaces, `omarchy refresh <thing>` puts an Omarchy default back, and `jarvis-kit uninstall` restores what was there before.

## 4. The parts you'll see

| Feature | What it does | Turn it on or off |
|---|---|---|
| **Live background** | The Jarvis HUD lives behind your windows and reacts when you talk to it, and windows go slightly see-through. It's still unless Jarvis is listening, thinking or speaking, to save battery. | `jarvis-theme on` / `off`; animation: `jarvis-theme motion auto\|on\|off` |
| **Island** | The pill at the top shows what Jarvis is saying. Click it to read the full text (`jarvis-said`). Right-click it to stop it talking. | always on with the HUD |
| **Notifications** | Every message goes through `jarvis-notify`: a desktop notification, plus the voice. When an agent or job finishes, you get a notification you can click to open its report. | `JARVIS_NOTIFIER` in kit.env (`desktop`, `file` or `none`) |
| **Morning brief and day wrap** | A spoken and written brief the first time you unlock after 07:00, and a wrap at 18:00. With the work module, it includes Gmail and Calendar. | `brief-watch.service`, `jarvis-eod.timer` |
| **Meeting alerts** (work) | A heads-up before each meeting with a Join button, music paused, and Jarvis kept quiet during the call. | `jarvis-meetings.service` |
| **Discord alerts** (work) | DMs are read out, and `jarvis-reply` drafts and sends replies in your style. | `jarvis-discord.service` |
| **Nudges** | Gentle reminders about your task list (`jtask`) and in the afternoon. | `jarvis-nudge.service`, `jarvis-afternoon.timer` |
| **Bar panel** | Switches, stats, running agents and sessions, in the top bar. | `jarviskit.panel` plugin |
| **Reading window** | `mdview FILE.md` opens any Markdown file fully rendered (tables, task lists) and refreshes as the file changes. | — |

Talk to it: hold `SUPER + ALT + V`, speak, and let go. Type to it: `SUPER + ALT + J`. Ask about what's on screen: `SUPER + SHIFT + J`.

## 5. Running agents the way we do

This is the main reason to have Jarvis. The idea is one long-lived Claude agent per product repo. Each agent keeps its own notes and memory, and you hand it work by voice, by typing, or from a backlog.

1. **Add an agent** to `~/.config/jarvis/agents.json`:
   ```json
   { "pdm": { "title": "PDM", "short": "pdm", "repo": "~/Work/real-estate-explorer", "product": "Real-estate explorer" } }
   ```
   Then run `jarvis-agent seed pdm`. That gives it its notes file and rules: work on a branch, open a PR into `dev`, never merge or deploy.
2. **Give it work.** Say "tell the PDM agent to fix the broken filter", or run:
   ```sh
   jarvis-agent run pdm "Fix the broken price filter on /search; open a PR into dev"
   ```
   It runs in the background, in its own worktree. When it's done, Jarvis speaks a one-line summary and posts a notification that opens the full report.
3. **Watch and steer.**

   | Command | What it does |
   |---|---|
   | `jarvis-jobs` | lists jobs |
   | `jarvis-agent open pdm` | opens the agent's session so you can talk to it directly |
   | `jarvis-agent list` | shows every agent |
4. **Small one-off jobs.** `jarvis-do "<task>"` gives a background Claude its own worktree for a single task. It never pushes.
5. **A backlog.** Write tasks under `## <product>` headings in a markdown file, map the headings to agents in `backlog.json`, and `jarvis-backlog` hands them out. `jarvis-autopilot` does that every 10 minutes if you switch it on. It's off by default.
6. **Daily-report fixer.** This reads a product's daily error report and fixes what it can. Leave it **off** on your laptop: Alex runs it, and it moves to the team server next.

   If two machines do run it, the second one stops when it sees today's fixer branch already on GitHub. That only catches runs that pushed a fix, though. Runs that changed nothing leave no branch, so the second machine would redo them.
7. **Night shift.** Tasks added with `jtask add "<task>" --for claude --project <repo>` run at 02:00.

Give agents the same standing rules we do. Put them in each agent's notes (`~/.local/share/jarvis/agents/<name>/notes.md`):
- PRs into `dev` only.
- Back up before running SQL.
- Ask before deleting customer data or touching live payments.
- No AI-API spend without an estimate someone has explicitly approved.

## 6. Install

```sh
git clone git@github.com:Revenue-Precision/jarvis-kit.git ~/Work/jarvis-kit && cd ~/Work/jarvis-kit
./install.sh --dry-run      # shows everything it would do; changes nothing
./install.sh                # asks your name, voice, modules and which extras to switch on
jarvis-kit setup-voice      # downloads the local voice once
jarvis-kit doctor           # checks everything is wired up
```

Pick the modules **core, agents, work, desktop**. Leave **self** off unless you want time-tracking. Before you start:
- Log in to Claude Code (`claude`).
- Connect Gmail and Calendar in Claude if you want the work brief.
- Install Superwhisper for speech-to-text.

Then just ask Jarvis for the rest.
