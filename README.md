# jarvis-kit

Jarvis is a voice and keyboard assistant built around Claude Code. It runs on a Mac, on an
[Omarchy](https://omarchy.org) laptop and on Windows.

## Install

Every install needs a paid Claude account (Pro, Max or Team). Pick your computer:

| | Mac | Linux | Windows |
|---|---|---|---|
| **Works on** | macOS 13 or later, Apple Silicon (M1 or newer) | Omarchy (Arch with Hyprland). On any other distribution the installer stops and says so | Windows 10 (1809) or later, or Windows 11. Installs from the `windows` branch |
| **Also needs** | Homebrew (the installer shows the line that installs it) | Nothing else | Git for Windows. No administrator rights |
| **Full guide** | [docs/MAC.md](docs/MAC.md) | [docs/START-HERE.md](docs/START-HERE.md) | `docs/WINDOWS.md` on the `windows` branch |

### Mac

1. Open Terminal (press `⌘ Space`, type Terminal, press Enter) and run this. It takes about half an hour, most of it downloads:
   ```sh
   git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit && ./install-mac.sh
   ```
   If Homebrew is missing, the installer prints the line that installs it. Run that, then run `./install-mac.sh` again.
2. Answer two questions: your name and, in one line, what you do.
3. A window called Jarvis opens. Allow the three things macOS asks for (Accessibility, Microphone, Screen Recording)
   and sign in to Claude, one button for each.
4. Hold `⌃⌥V` and speak, or press `⌃⌥H` and type. `jarvis doctor` checks everything at any time.

### Linux (Omarchy)

1. Open a terminal and run:
   ```sh
   git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit && ./install.sh
   ```
   `./install.sh --dry-run` first shows exactly what it would do.
2. Answer two questions: your name and, in one line, what you do.
3. Run `claude` and sign in with your Claude account, then `jarvis` to open Jarvis.
4. Hold `SUPER+ALT+V` and speak, or press `SUPER+ALT+J` and type. `jarvis doctor` checks everything at any time.

### Windows

1. Open PowerShell (press the Windows key, type PowerShell, press Enter) and run:
   ```powershell
   git clone -b windows https://github.com/Revenue-Precision/jarvis-kit; cd jarvis-kit; powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
   ```
   It adds Python and jq if they are missing, then asks a few questions. Say yes to Jarvis Chat: the window comes
   ready-made, a 40 MB download.
2. Install Claude Code and sign in: `irm https://claude.ai/install.ps1 | iex`, then `claude` once.
3. Open **Jarvis Chat** from the Start menu. The first start may show SmartScreen (the app isn't signed yet):
   More info, then Run anyway.
4. `jarvis-kit doctor` in Git Bash checks everything at any time.

Windows has the agents, the scheduled jobs, the voice and Jarvis Chat. What it doesn't do yet is listed in
`docs/WINDOWS-CAPABILITIES.md` on the `windows` branch.

### After installing

- What to say on day one: [docs/FIRST-10-MINUTES.md](docs/FIRST-10-MINUTES.md) ([on a Mac](docs/FIRST-10-MINUTES-MAC.md)), or run `jarvis tips`.
- A first install is a *team install*: the work module, automatic updates, trust for every folder under your work
  folder, background jobs that may send email, and the rule that has Claude push Jarvis changes to the kit. Each has
  its own switch: Jarvis Chat › Settings › Advanced › Team, or `jarvis-ctl set work|pushrule|updates|trust|send on|off`.
  `--no-team` at install starts with all five off ([docs/OUTSIDE-INSTALL.md](docs/OUTSIDE-INSTALL.md)).
- Update with `jarvis-kit update`; remove with `jarvis-kit uninstall`.

The rest of this page is reference.

## What it is

Jarvis is a voice and keyboard assistant for an [Omarchy](https://omarchy.org) laptop (Arch + Hyprland), built
around Claude Code. You hold a key and talk (or type), and it drives the desktop, runs background jobs that report
back by voice, gives you a morning brief and an end-of-day wrap, keeps a small task list, and can run long-lived
Claude agents for your product repos. It started as Alex's own setup. This kit packages it so anyone
can install it on their own computer, one module at a time, with their own name, voice and keys.

**The five team settings.** A first install switches on the work module, automatic updates, trust for your work
folder, email from background jobs and the push-to-the-kit rule. Switch any of them off in Jarvis Chat › Settings › Advanced › Team, or `jarvis-ctl set work|pushrule|updates|trust|send on|off`; [docs/OUTSIDE-INSTALL.md](docs/OUTSIDE-INSTALL.md) says what each does.

Everything runs as your user: shell and Python scripts in `~/.local/bin`, systemd **user** units, an Omarchy shell
plugin for the HUD and bar panel, and one included Hyprland file for the keys. Speech-to-text goes through
Superwhisper. Text-to-speech is Kokoro, running locally. The thinking is `claude -p` on your own Claude account.

More reading after setup: **[docs/start-here-mac.md](docs/start-here-mac.md)** (side note for anyone coming from a Mac:
shortcuts, safety switches, where settings live, how to run agents) and **[docs/GETTING-STARTED.md](docs/GETTING-STARTED.md)** (the quick
box vs the Jarvis chat, agents, `jarvis doctor`, voice, when stuck).

**Three versions:** the **laptop** kit (Omarchy; modules below, `./install.sh`), **Jarvis for Mac** (macOS 13+,
`./install-mac.sh`, see [docs/MAC.md](docs/MAC.md): the same modules, with Hammerspoon in place of Hyprland and the
Omarchy shell, plus a "Needs you" tray and routines) and the **team server** (Ubuntu 24.04, headless,
`./install.sh --profile server`, see [docs/server-setup.md](docs/server-setup.md)).

## Modules

| Module | Default | What you get |
|---|---|---|
| **core** | always | **Voice out:** `say` (Kokoro, local), `say-mute`/`say-stop`/`say-toggle`. **Voice in:** `voice-command` (hold SUPER+ALT+V, Superwhisper → Claude Haiku → desktop action), instant no-AI shortcuts (`fast.tsv`), `jarvis-ask` (typed), plus an optional "Hey Jarvis" wake word and webcam gestures. **Jobs:** `jarvis-do` hands a job to a background Claude (own branch in the repo's checkout, which is locked and put back afterwards; never pushes) and reports back by voice; `jarvis-jobs`. Narrow modes for jobs that must stay small: `--no-send` (sends nothing, runs no code), `--only-edit FILE` (edits that file only, runs no code), `--read-only` (reads, runs only commands that can't write or start a program, writes one answer file). **Briefs:** `morning-brief` (first unlock after 07:00 via `brief-watch`), `jarvis-eod` (18:00 day wrap), `jarvis-brief` (the reader, opened from the notification). **HUD:** the `jarviskit.hud` shell plugin (listening/thinking/speaking overlay + type-to-Jarvis prompt; the **live background**, `jarvis-theme on`, puts it behind your windows and is on by default; click the island to read what was said with `jarvis-said`, right-click to stop it) and the `jarviskit.panel` bar widget (switches, stats, sessions). **Control/logs:** `jarvis-ctl`, `jarvis-log`, `jarvis-stats`, `jarvis-insights`, `jarvis-claude` (runs `claude` and logs what each call cost). **Models:** `jarvis-models` (which model takes which task: a fast, a balanced and a deep Claude model, and optionally one on your own computer through Ollama or LM Studio; off until you switch it on, see [docs/MODELS.md](docs/MODELS.md)). **Persona:** `persona.md`, `names.md`. Also `mdview` (Markdown reading window), `jtask` tasks + bar menu, focus mode, "where was I?", look-at-this (SUPER+SHIFT+J), YouTube/Spotify by name, the HUD theme and an optional crash fixer. **Your scheduled agents:** `jarvis-agents` (every agent that runs on a timer: how its last run went, when it runs next, its questions for you; ask one something, run it now, switch it on or off on this computer; Jarvis Chat's Agents tab shows them), with an optional read-only review that suggests small improvements (`jarvis-agents-review.timer`, weekdays at 12:15, off until you switch it on). |
| **agents** | on | `jarvis-agent` (one long-lived Claude Code session per product repo: `list`, `open`, `seed`, `run`), `jarvis-session` (your main "jarvis" session; `send "text"` hands it a message), an **empty** `agents.json`, a Playwright browser MCP config for agents, and a systemd drop-in that closes agent browsers cleanly. |
| **work** | on (off with `jarvis-ctl set work off` or `--no-team`) | *Built around one company's way of working, configurable.* The Gmail + Google Calendar morning brief, the meeting bodyguard (heads-up, Join button, music paused and Jarvis kept quiet during calls), Discord DM alerts + `jarvis-reply` (writes and sends replies in your style by driving the Discord window), the 02:00 night shift (`jtask --for claude`), backlog → agents (`jarvis-backlog`, `jarvis-autopilot`, the panel's Work view; dated items wait for their date, fair share across products), the **agent loop** (`jarvis-loop`, opt-in: Hub cards → claimed → `jarvis-agent` build with a turn cap and a Stop hook that runs the checks → read-only reviewer that blocks only on evidence + Vercel preview smoke test → one review card; one lane per person, launchd on macOS; see [docs/agent-loop.md](docs/agent-loop.md)), the **Ops watchdog** (`jarvis-watchdog`, opt-in: read-only, no-AI checks of sites, payment flags, daily cron jobs, production deploys and a GPU model; one Hub task + notification per failure, closed on recovery; config `watchdog.json`), the daily-report fixer (`jarvis-report-fixer`), `jarvis-release` (opt-in, for the Vercel owner: merges the team's "Dev → main" PRs as a merge commit so production isn't "Blocked") and `jarvis-deploy` (the deploy-hook fallback; see [docs/DEPLOYS.md](docs/DEPLOYS.md)). |
| **desktop** | on | Windows-style desktop. The **switcher** (Alt+Tab with live previews on every screen, C++/Qt) **swipes** (3/4-finger touchpad gestures, C++/Qt) and **Jarvis Chat** (a normal chat window over Claude Code for people who'd rather not use a terminal, C++/Qt; its Agents tab shows your scheduled agents as a Map, Cards or a List, in the Plain look or, one click away, HUD) as sources to build. Super+arrows, Super+Down minimise/restore (`window-down`, `window-restore`), tap Super for the menu, Super+V clipboard, Windows-style maximise on floating workspaces (`winmax.lua`). |
| **self** | **off** (opt-in) | Self-tracking: `jarvis-self-timeline` records which windows you focus and when you're idle (local only, terminal command lines reduced to the program name, kept 120 days), and `jarvis-self-report` writes a weekly "where did the week go" report to your briefs folder. **Personal features** (`jarvis-personal`, every one off until you switch it on in `~/.config/jarvis/personal/settings.env`; see [docs/PERSONAL.md](docs/PERSONAL.md)): birthday/date/admin reminders in the brief 7 days and 1 day before, a short Sunday personal review, a child's learning minutes vs a daily target, an evening wind-down line, a daily 1–3 question interview that adds to your profile, and a personal context for voice Jarvis. |
| **server** | `--profile server` | *Headless team server (Ubuntu 24.04), not a laptop.* Installs on its own: no voice, desktop or keys. Reuses the headless scripts (`jarvis-agent run`, `jarvis-claude`, `jarvis-do`, night shift, backlog/autopilot, report fixer) and adds `jarvis-server` (scheduled error-fix, SEO, code-check and daily-report passes per product repo, the report's planned tasks as a feedback loop, optional Hub offers and GitHub-issue input, auto-merge rules that ship off), `jarvis-status` (+ `status.json` and a read-only page) and `jarvis-display` (optional virtual screen to watch the agents' browser). PR-only into `dev`, pause switch, 3 agents at once, usage-limit pause, audit log. See **[docs/server-setup.md](docs/server-setup.md)** and [docs/hub-format.md](docs/hub-format.md). |
| **mac** | by itself on macOS | *Jarvis for Mac: added automatically when the installer runs on a Mac; it can't be picked on Linux.* Hammerspoon Lua for the keys (hold `⌃⌥V` to talk, `⌃⌥H` to type, `⌃⌥L` look at this; none clashes with macOS, Rectangle or Magnet), the **island** under the notch, the **Needs you** tray (`⌃⌥N`: approvals, agent decisions, Claude Code sessions waiting on you, finished jobs, PRs to review), the **Jarvis menu** in the menu bar and a **set-up window** with a button for each thing macOS has to allow; all of it follows light and dark mode and the Accessibility display switches; **`jarvis-mac`** (windows, apps, and buttons, fields and menus inside apps through Accessibility, without taking over your pointer); `jarvis-needs`, `jarvis-approve` (nothing irreversible without your yes), `jarvis-sessions` (every Claude Code session and what it's doing, from hooks), `jarvis-routine` (a recurring job in one sentence, or a ready-made agent switched on from a template: Slack to tasks, Email replier, Call report after a meeting and ten more, also under **New Agent…** in Jarvis Chat); launchd agents made from the kit's own unit files (`systemctl --user` works as on Linux); Mac versions of the desktop-bound scripts. The desktop module isn't installed on a Mac. See **[docs/MAC.md](docs/MAC.md)**. |
| **your own profile** | `--profile <folder>` | Optional private preset kept **outside** this repo: `profile.env` (kit.env values), `home/` (your config files) and `hypr/*.lua` (exact keybindings). Alex's lives in `~/Work/jarvis-profile-alex`. Everyone else starts from the empty templates. |

## The installer in detail

The steps are at the top of this page. On Omarchy:

```sh
git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit   # the team: gh repo clone Revenue-Precision/jarvis-kit ~/Work/jarvis-kit
./install.sh --dry-run          # see exactly what it would do
./install.sh                    # asks your name and one line about you, then installs the recommended setup,
                                # downloads the voice, offers to build Jarvis Chat, and runs the doctor
jarvis doctor                   # any time: checks everything, ends with a numbered list of plain fixes
```

`./install.sh --custom` asks about every module, the voice, the work settings and each optional unit instead.
Non-interactive: `./install.sh --yes --modules core,agents,desktop --name Sam --voice af_heart`.
Your own private preset: `./install.sh --profile ~/Work/jarvis-profile-<you>`. The team server: `./install.sh --profile server` (see docs/server-setup.md).

What the installer does:

1. **Checks dependencies** for the modules you picked and lists any that are missing (required and optional).
2. **Asks** your name and one line about you. The recommended setup is modules core, agents and desktop (and work in a team install), voice
   `af_heart`, the live background on, optional units off, and any Jarvis key you already use left as yours. Missing
   packages are offered as one `omarchy pkg add`. With `--custom` it asks about each of those instead.
3. **Writes `~/.config/jarvis/kit.env`.**
4. **Copies files** into `~/.local/bin`, `~/.config/...` and `~/.local/share/...`, filling the `*.tmpl` templates
   from kit.env. It keeps your existing Jarvis config files (persona, shortcuts, agents.json, ...) unless you pass
   `--overwrite-config`. Anything it replaces is backed up first.
5. **Keybindings.** It compares the Jarvis keys with your current binds (the running Hyprland and your own
   `~/.config/hypr/*.lua`). On a clash it asks whether to skip, replace or keep both (`--bind-clash`; `--yes` skips).
   It writes the result to `~/.config/hypr/jarvis-kit.lua` and adds a single `pcall(require, "hypr.jarvis-kit")` line
   to `hyprland.lua`, after backing that file up. Your own `bindings.lua` is not edited.
6. **Shell plugins.** Enables `jarviskit.hud` and `jarviskit.panel` with `omarchy plugin enable`, backing up `shell.json` first.
7. **Units.** Installs the systemd user units and enables the module defaults (`--no-systemd` copies them only).
8. Records everything in `~/.local/share/jarvis-kit/manifest` and copies itself there, so the `jarvis-kit`
   command keeps working after you delete the clone.

After the files it downloads the voice (`jarvis-kit setup-voice`; `--no-setup-voice` skips it), offers to build Jarvis
Chat, switcher and swipes as Arch packages (`--build-apps` does it without asking; `makepkg -si`, so it asks for sudo)
and runs `jarvis-kit doctor --summary`. Those three happen only on an interactive install into your own HOME, never in
`--yes`, dry runs, tests or updates.

**`jarvis`** is the one command to remember: `jarvis` opens Jarvis Chat (or the Jarvis terminal), `jarvis "text"` is the
quick box, `jarvis agents` opens Jarvis Chat on the Agents tab (in a terminal: `jarvis-agents list`), `jarvis tips` /
`jarvis start` open the day-one and setup guides, `jarvis doctor`, `jarvis update`, `jarvis pause` / `resume`.

## Configure

**Notifications** all go through `jarvis-notify`. `JARVIS_NOTIFIER` in kit.env picks the sink: `desktop` (laptops:
notify-send, the brief reader and the voice, as before), `file` (the server: `~/.local/state/jarvis/inbox.jsonl`), `dryrun`
or `none`. **`jarvis-ctl pause`** / `resume` is a kill switch for every Claude call Jarvis makes, on laptops too.

Everything personal lives in **`~/.config/jarvis/kit.env`**. Scripts read it each time they run. The config
templates (persona, names, shortcuts, MCP config) are filled in from it, so after you edit it, run
**`jarvis-kit render`**: any files that change are backed up first.

| Variable | Used for |
|---|---|
| `JARVIS_USER_NAME` | what Jarvis calls you, in every prompt |
| `JARVIS_VOICE`, `JARVIS_VOICE_NAME` | Kokoro voice id (also in `~/.config/say/voice`) and its name in notifications |
| `JARVIS_USER_CONTEXT` | one line about your role and products, for the persona |
| `JARVIS_MODULES`, `JARVIS_PROFILE` | what's installed (morning-brief uses the Gmail/Calendar version only with `work`) |
| `JARVIS_WORK_DIR`, `JARVIS_BRIEFS_DIR` | where your repos are (default `$HOME/Work`), where briefs go (default `$HOME/Work/briefs`) |
| `JARVIS_WORK_CONTEXT`, `JARVIS_BACKLOG` | optional markdown files: company/people/priorities, and the backlog agents work from |
| `JARVIS_COMPANY`, `JARVIS_GITHUB_ORG`, `JARVIS_VERCEL_TEAM` | names.md; example backlog repos; the agents' Vercel rule (left out if empty) |
| `JARVIS_HUB_EMAIL`, `JARVIS_HUB_SERVER`, `JARVIS_HUMAN_LOOKBACK_DAYS` | "For you" (`jarvis-human`): your Hub address (else the assignee whose address starts with your first name), the Hub MCP server's name in `~/.claude.json` (default `hub`, empty = no Hub), how far back the first scan of agent reports goes (default 7 days) |
| `JARVIS_OPS_CONTACT` | who agents tell you to ask when they need a key or a billing change |
| `JARVIS_DISCORD_CONTACT`, `JARVIS_DISCORD_SELF_NAME`, `JARVIS_STYLE_DIR` | Discord: who you DM most, your display name, an optional folder with `style-profile.md` and `archive/typed.jsonl` so replies sound like you |
| `JARVIS_SESSION_TITLE` | regex for the window title of your main Jarvis Claude session (`jarvis-session`) |
| `JARVIS_AGENTS_OPEN` | `terminal` opens agents (Talk to Agent, Resume Last Run, `jarvis-agent open`) in a terminal, as before; unset, they open as chats in Jarvis Chat when it is installed |
| `JARVIS_PANEL_ANTIGRAVITY` | `1` adds an **Antigravity** button to the bar panel that opens the `agy` CLI in a terminal (or focuses it); shown only when `agy` is on PATH. Off (`0`) by default |
| `JARVIS_PLAYWRIGHT_MCP`, `JARVIS_CHROMIUM` | browser tools for agents (filled in by the installer) |
| `JARVIS_FIXER_*` | the daily-report fixer, below |

Other config, all in `~/.config/jarvis/` unless noted:
- `persona.md`, `names.md` (the words speech-to-text gets wrong).
- `~/.config/voice-command/shortcuts.md` (phrase → command), plus `shortcuts.d/*.md`, and `fast.tsv` (instant, no-AI regexes).
- `agents.json`: `{name: {title, short, repo, product}}`. Add an agent, then run `jarvis-agent seed <name>`.
- `backlog.json` (`## heading` → agent and GitHub repo; see `backlog.example.json`), `autopilot.json` (off by default; `maxPerAgentPerDay` caps each product) and `watchdog.json` (the Ops watchdog's checks; `jarvis-watchdog --help` shows every kind; the team's own is in `profiles/server`).
- `focus-distractions` (window classes parked during focus).
- `models.json`: which model does what. As shipped every script uses the model it names (voice on Claude Haiku, briefs on Sonnet, background jobs on Opus). `jarvis-models set routing on` lets a router pick per task by its type and how hard it looks, `jarvis-models local on` adds a model on your own computer for small things, and `jarvis-models rule <feature> <model>` gives one agent its own model. `jarvis-models connect` adds the other AI tools you pay for (ChatGPT, Gemini, an API key, a model on your computer spoken to directly): each takes the kind of task you give it, cheapest first, calls that only need an answer go to them while Claude is at its usage limit, and `jarvis-models savings` says how much never touched Claude. The file is yours: the installer writes it once and never replaces it. See [docs/MODELS.md](docs/MODELS.md).
- Optional bar widget for the task list: add a command widget to `~/.config/omarchy/shell.json` with `"exec": "~/.config/omarchy/bar/scripts/jtask-status"`, `"onClick": "~/.local/bin/jtask-menu"`, `"interval": 5` (the installer leaves your bar layout alone).
- self-tracking only: `app-names.json`, `app-projects.json`, `project-keys.json`.

### Daily-report fixer (work)

Your product emails a daily report of errors and unhappy users. Each morning `jarvis-report-fixer` reads the
reports it hasn't handled yet, investigates in production (SELECT-only Supabase, read-only Vercel logs) and fixes what
it can on a branch in the repo's own checkout (locked; its branch and uncommitted work are put back afterwards). It then pushes and opens a PR (never merges). To set it up, fill these in
kit.env: `JARVIS_FIXER_REPO` (a checkout), `JARVIS_FIXER_REPORT_FROM` (sender address),
`JARVIS_FIXER_REPORT_SUBJECT`, `JARVIS_FIXER_BASE` (branch), `JARVIS_FIXER_NAME`, `JARVIS_FIXER_SUPABASE_PROJECT`/`_ID`,
`JARVIS_FIXER_VERCEL_PROJECT`, `JARVIS_FIXER_NOTES` (any extra instruction), `JARVIS_FIXER_ID` (its folder under
`~/.local/share/jarvis/agents`) and `JARVIS_FIXER_AGENT` (its name in agents.json, so "Open session" works). Then run
`systemctl --user enable --now jarvis-report-fixer.timer`. Until `JARVIS_FIXER_REPO` and `JARVIS_FIXER_REPORT_FROM` are
set, it exits quietly.

## Updates

The kit updates itself. `jarvis-kit-update.timer` checks GitHub at 09:00 and 14:00. When there's something new, it
pulls into your clone, reinstalls, and sends a notification that opens what changed. **Any kit file you've edited is
kept as yours**: the update skips it and lists it in the report. Your config files (persona, agents, kit.env) are
always kept.

The desktop apps update too. If you have Jarvis Chat, the switcher or swipes installed and the update brings a newer
version (or changed sources), it rebuilds them. Installing a package needs sudo: if yours needs no password it's
installed straight away; otherwise you get an **Update ready** notification ("Jarvis Chat 0.4.0 is ready — run
jarvis-kit apps to install") and `jarvis-kit doctor` lists it. An app that's open keeps running the old version until
you close and reopen it (the switcher and swipes switch over at your next login); nothing is stopped for you.

On a Mac the one desktop app is Jarvis Chat, and it needs no password: an update rebuilds the app you have when the
update changed it (a few minutes, with Homebrew's Qt) and a notification says the new one is installed, or that it
didn't build and where the log is. `jarvis apps` builds it by hand.

```sh
jarvis-kit update --check   # what's new, without applying it
jarvis-kit update           # apply now
jarvis-kit apps             # install the desktop apps an update built (asks your password once)
systemctl --user disable --now jarvis-kit-update.timer   # stop automatic updates
```

If you change files inside the clone itself, updates wait until you commit or undo them. Installs from before 0.2.2
switch this on with `git -C ~/Work/jarvis-kit pull && ~/Work/jarvis-kit/bin/jarvis-kit update`.

## Uninstall

```sh
jarvis-kit uninstall --dry-run   # what it would remove and restore
jarvis-kit uninstall
```

Uninstall disables the units and plugins it enabled and removes its line from `hyprland.lua`. It then deletes the
files it installed and **restores every file it had backed up**. It doesn't touch your data: tasks, jobs and agent
notes in `~/.local/share/jarvis`, your briefs folder and the Kokoro model all stay. Backups are kept in
`~/.local/share/jarvis-kit/backups`.

## Requirements

- Omarchy with the **Lua** Hyprland config (`~/.config/hypr/hyprland.lua`), `omarchy`, `omarchy-shell` (for the HUD/panel plugins), `uwsm-app`, `xdg-terminal-exec`.
- **Claude Code** (`claude`) logged in to your Claude account. Gmail and Google Calendar connectors are needed for the work brief and meetings, and Supabase/Vercel connectors for the agents and fixer.
- **Superwhisper** (`superwhisper` CLI) for speech-to-text.
- PipeWire (`pw-play`, `pw-record`, `pw-dump`), `jq`, `python3`, `glow`, `grim`, `wl-copy`, `notify-send`, `curl`, `git`.
- Optional: `yt-dlp` + `mpv` (YouTube), Spotify desktop, `wtype` (Discord replies), `gh` (backlog/PRs), `ghostty` (agent windows), `playwright-mcp` + `chromium` (agent browser testing), `qs` (self-tracking idle), `qmake6`/`make`/`makepkg` (building switcher, swipes and Jarvis Chat).
- Disk: the Kokoro model is about 340 MB. The wake word and gestures each need a Python venv (`jarvis-kit setup-wake`, `jarvis-kit setup-gestures`).

`jarvis-kit doctor` checks all of this, plus whether Hyprland loaded the keys and whether any Jarvis key fires twice.

## Revenue Precision–specific parts

These parts came from Alex's work at Revenue Precision. They're kept but made configurable, and they're harmless if
you leave them unset:

- **work module**, all of it: the morning brief assumes Gmail + Calendar connectors. Discord replies drive the
  Discord web app window. Backlog/autopilot assume a markdown backlog with `- [ ]` items, an owner in `*italics*` and
  product repos on GitHub with `jarvis/*` branches. The report fixer assumes a daily report e-mail and a Supabase +
  Vercel stack.
- **agents**: the `run` prompt's house rules (the repo's own checkout, never worktrees or clones; one branch and PR per fix, browser-test before every PR, run your
  own SQL and backfills, ask before deleting customer data or touching live Stripe) are RP's way of working. Edit
  `jarvis-agent` if your team works differently.

## Your own profile

Personal presets aren't in this repo. A fresh install gets **empty templates**: a persona with sections to fill in,
names, shortcuts, and an empty `agents.json`. To keep your exact setup for reinstalls, copy your files into a folder
of your own (`profile.env`, `home/...`, `hypr/*.lua`) and pass it with `--profile <folder>`.

## Layout

```
install.sh              installer
install-mac.sh          on a Mac: Homebrew tools + Hammerspoon first, then install.sh
bin/jarvis-kit          doctor / render / uninstall / setup-voice|wake|gestures / status
lib/                    common.sh (shared shell), kitlib.py (kit.env, templates, keybinding clash scan), mac-boot.sh (Homebrew bash + GNU tools on a Mac)
modules/<m>/module.conf description, dependencies, units, plugins
modules/<m>/home/       files as they land in $HOME (*.tmpl are filled from kit.env)
modules/<m>/hypr/       keybinding fragments combined into ~/.config/hypr/jarvis-kit.lua
modules/desktop/apps/   switcher, swipes and jarvis-chat sources (bin/build, bin/test, bin/install)
modules/mac/            Jarvis for Mac: home/ (always), home-<module>/ (with that module), skip (left out on a Mac), PARITY.tsv (every script: shared, ported or skipped)
profiles/server/        the RP team-server preset (products, PDM and PGOU first)
docs/MAC.md             Jarvis for Mac: install, first-run checklist, keys, Needs you, routines, jarvis-mac
docs/START-HERE.md      start here: seven setup steps, each with what you should see
docs/FIRST-10-MINUTES.md what to say on day one (partner/sales and developer examples); FIRST-10-MINUTES-MAC.md is the same for a Mac
docs/USABILITY-AUDIT-*  where first-time users got stuck, what was fixed, what's left
docs/start-here-mac.md  coming from a Mac: new users (from macOS/Windows), OS-level control, customising, running agents
docs/GETTING-STARTED.md one-page day-one tutorial: quick box vs Jarvis terminal, agents, doctor/take, voice, when stuck
docs/server-setup.md    the team server: accounts/tokens, Hetzner box, hardening, install, smoke test, guardrails
docs/DEPLOYS.md         Vercel deploys without a paid seat each: jarvis-release (Fil's Jarvis merges release PRs), rules for everyone, fallbacks
docs/hub-format.md      status.json / daily-report formats and the Hub MCP tools the server expects
tests/                  scrub.sh (secrets/personal data), run.sh (dry run + throwaway-HOME installs), server.sh (server profile), deploy.sh (jarvis-deploy), release.sh (jarvis-release), mac.sh (Jarvis for Mac on a pretend Mac; mac/ has the Hammerspoon mock)
```

Before every commit, run `tests/scrub.sh` and `tests/run.sh` (it runs `tests/mac.sh` too).
