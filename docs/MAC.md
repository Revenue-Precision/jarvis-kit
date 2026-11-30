# Jarvis for Mac

Jarvis runs on macOS as well as on Omarchy. It is the same Jarvis: you hold a key and talk (or type), it drives the
Mac, runs background jobs that report back by voice, gives you a morning brief and a day wrap, keeps a small task
list and runs long-lived Claude agents for your product repos. On a Mac it also gives you one place for everything
that is waiting on you, and recurring jobs you set up in a sentence.

This page is the install guide and the reference for what is different on a Mac. What to say on day one is in
[FIRST-10-MINUTES.md](FIRST-10-MINUTES.md); it applies as it is, with the keys below.

**Status: new, and built without a Mac to hand.** Everything that can be checked off a Mac is tested
(`tests/mac.sh`: the installer, every script, the schedule, the hooks, and the Hammerspoon code against a mock). What a
real Mac draws and allows has not been tried yet. [The first-run checklist](#first-run-checklist) below is that test:
if a step doesn't do what it says, tell Jarvis ("the island didn't appear, fix it") or paste the line into a Jarvis
chat. Fixes go back into the kit for everyone.

## How it fits together

| On Omarchy | On a Mac |
|---|---|
| Hyprland keys (`~/.config/hypr/jarvis-kit.lua`) | **Hammerspoon**, a free Mac automation app: `~/.hammerspoon/jarvis/keys.lua` |
| HUD and bar panel (Omarchy shell plugins) | The **island** under the notch, the **Jarvis menu** in the menu bar, the **Needs you** tray (also Hammerspoon) |
| `hyprctl`, `omarchy ...` to drive the desktop | **`jarvis-mac`**: windows, apps, buttons and menus inside apps, keys, volume, screen |
| systemd timers and services | **launchd** agents, made from the kit's own unit files (`systemctl --user ...` works the same) |
| Superwhisper for speech to text | **whisper.cpp** on the Mac itself (or a `superwhisper` command if you have one) |
| Kokoro voice | Kokoro once downloaded; until then the Mac's built-in voice |
| Jarvis Chat (Qt) | The same app, built with Homebrew's Qt |
| Alt+Tab switcher, swipes, Super+arrows | Not installed: macOS has its own (optional window snapping, below) |

The scripts in `~/.local/bin` are the same files as on Omarchy wherever that is possible (40 shared, 17 with a Mac
version, 5 left out: `modules/mac/PARITY.tsv` lists each one and why). Jarvis is still text files in your home
folder: you can read and change all of it, and so can Jarvis.

## Install

You need macOS 13 or newer, a Claude account with Claude Code, and about 15 minutes.

**1. Homebrew** (the standard way to add command-line tools on a Mac). If `brew --version` prints a version, skip
this.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

**You should see:** "Installation successful!", and two "Next steps" lines to paste so `brew` is on your PATH.

**2. Claude Code**, logged in.

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

```sh
claude
```

In Claude, type `/login`, log in with your Claude account in the browser, then `/exit`.

**3. Get the kit and install.**

```sh
brew install gh && gh auth login
```

```sh
gh repo clone Revenue-Precision/jarvis-kit ~/Work/jarvis-kit && cd ~/Work/jarvis-kit
```

```sh
./install-mac.sh
```

`install-mac.sh` installs what is missing with Homebrew (bash 5, GNU tools and a current python3 for the kit's scripts, jq, sox,
whisper.cpp, cmark-gfm, glow, and the Hammerspoon app), then runs the normal installer: it asks your name and one
line about you, installs, offers to build Jarvis Chat, downloads the voice, and runs the doctor.
`./install-mac.sh --check` only lists what is missing; `./install.sh --dry-run` shows everything the installer would do.

**You should see:** "Done." and a short "Next" list. Your own shell, bash and tools are left as they are.

**4. Open Hammerspoon and give it three permissions.** Open Hammerspoon (Spotlight: "Hammerspoon"). It lives in the
menu bar. (Jarvis switches on "Launch Hammerspoon at login" itself, because it lives there; `autoLaunch = false`
in `~/.config/jarvis/mac.lua` leaves that alone.) Then:

```sh
jarvis-mac permissions ask
```

macOS asks, or sends you to **System Settings > Privacy & Security**. Switch Hammerspoon on under:

| Permission | What Jarvis uses it for |
|---|---|
| **Accessibility** | The keys, moving windows, pressing buttons and filling fields inside apps |
| **Screen & System Audio Recording** | "Look at this" (a screenshot of the window you're in) |
| **Microphone** | Hold-to-talk |

Quit and reopen Hammerspoon after Screen Recording. The first time Jarvis scripts an app (Spotify, Terminal) macOS
asks once more ("Hammerspoon wants to control ..."): allow it.

**You should see:** a **J** in the menu bar. Click it for the Jarvis menu.

**5. Speech to text.**

```sh
jarvis-kit setup-stt
```

Downloads the whisper.cpp model (about 150 MB, once). It understands many languages. For better accuracy at the
cost of speed, set `JARVIS_STT_MODEL="small"` (or `large-v3-turbo`) in `~/.config/jarvis/kit.env` and run it again.

**6. Check everything.**

```sh
jarvis doctor
```

**You should see:** "All good.", or a numbered list of plain fixes.

## First-run checklist

Do these once, in order. Each line says what should happen.

1. Click **J** in the menu bar. *The Jarvis menu opens: Needs you, Type to Jarvis, Sessions, Agents, Jobs, Routines.*
2. Press `⌃⌥J`, type `open Safari`, press Enter. *A pill appears under the notch ("open Safari"), Safari opens, Jarvis says so.*
3. Hold `⌃⌥V`, say "put this on the left half", let go. *The pill shows "Listening…", then your words; the window moves.*
4. Press `⌃⌥.` while Jarvis is talking. *It stops at once.*
5. Press `⌃⌥⇧J` in any window. *"Looking…", then a short spoken answer about what's on screen.*
6. Type `⌃⌥J` → `research the three best standing desks under 500 and report back`. *"On it." Later: a spoken result, and the job under Jobs in the menu.*
7. In a terminal run `claude` and ask it to run a command it must ask permission for. *The pill shows "● 1 needs you"; `⌃⌥N` opens the tray with that session and an Open session button.*
8. `jarvis-routine add "every weekday at 9, tell me what's on my calendar today"`. *"Routine added: ..."; it shows under Routines in the menu.*
9. In Notes, with a note open: `jarvis-mac ui`. *A numbered list of the window's buttons and fields.* Then `jarvis-mac menu "File > New Note"`. *A new note, and your pointer didn't move.*

## Keys

The Jarvis modifier is **Control + Option** (`⌃⌥`).

| Keys | What it does |
|---|---|
| `⌃⌥V` (hold) | Talk: speak, let go |
| `⌃⌥J` | Type to Jarvis |
| `⌃⌥⇧J` | Look at this window |
| `⌃⌥N` | Needs you |
| `⌃⌥.` | Stop talking / dismiss |
| `⌃⌥⇧H` | Mute or unmute the voice |
| `⌃⌥⇧P` | Camera and mic listening off / on (wake word, gestures) |

Change any of them, hold a single key to talk (`holdKey = "rightalt"`), or switch on window snapping (`⌃⌥` +
arrows) in **`~/.config/jarvis/mac.lua`**. That file is yours: updates never touch it. Then `jarvis-mac reload`.
`jarvis-mac keys` lists what is bound and anything that was skipped because macOS already uses it.

## Needs you

One list of everything that is waiting on you. It drops from the notch with `⌃⌥N`, or by clicking the pill when it
says "● 2 need you".

| On the list | Where it comes from |
|---|---|
| **Approve** | Jarvis or an agent wants your OK before it sends, buys or deletes something (`jarvis-approve`). Approve or Reject; nothing goes out without a yes |
| **Decision** | An agent stopped because the call is yours |
| **Session** | A Claude Code session asked permission or a question, or finished a long piece of work |
| **Job failed / Job done** | Background jobs, with their report |
| **Review** | Pull requests your agents opened (work module) |

From the keyboard or the voice: `jarvis-needs`, "what needs me?", "approve it".

Jarvis knows about your Claude Code sessions through hooks the installer adds to `~/.claude/settings.json` (your
own settings and hooks are left as they are; `./install.sh --no-claude-hooks` skips this). `jarvis-sessions` lists
every session with what it's doing; `jarvis-sessions open <id>` brings its terminal forward, or resumes it.

## Routines

A recurring job, said in one sentence:

```sh
jarvis-routine add "chase late invoices every Monday at 9"
```

```sh
jarvis-routine add "when a file lands in ~/Documents/Contracts, summarise it and add the dates to my list"
```

Or say it: "every Friday at four, draft my week's summary". Jarvis turns the sentence into a schedule (or a watched
folder) and a task. When it fires, the task runs as a background job: the result is spoken, lands under Jobs and in
the tray. `jarvis-routine list | run | pause | resume | rm`. Routines skip weekends unless the sentence says
otherwise, and stop while Jarvis is paused (`jarvis-ctl pause`).

## Controlling the Mac: `jarvis-mac`

`jarvis-mac help` lists everything. The voice and the quick box use it for you; jobs and agents can read apps with it.

```sh
jarvis-mac windows                      # what's open
jarvis-mac focus "Safari"               # bring a window forward
jarvis-mac tile left                    # left half (right, max, center, left-third, top-left, ...)
jarvis-mac ui                           # the front window's buttons and fields, numbered
jarvis-mac press "Send"                 # press one, without moving your pointer
jarvis-mac set "Subject" "Quote"        # fill a field
jarvis-mac menu "File > Export as PDF…"
jarvis-mac read                         # the text in the window
jarvis-mac volume 30 · brightness +15 · dark toggle · media next · lock
```

`press`, `set`, `menu` and `read` go through macOS Accessibility, so your mouse and keyboard stay yours while Jarvis
works in an app; a small ring shows where it is acting. Apps that draw their own controls don't expose much: there
Jarvis falls back to `jarvis-mac click X Y` and `jarvis-mac type`, which do use the pointer and keyboard for a
moment. There is no second cursor.

## Settings and switches

| What | Where |
|---|---|
| Your name, voice, work settings | `~/.config/jarvis/kit.env`, then `jarvis-kit render` |
| Keys, hold-to-talk key, window snapping, island width | `~/.config/jarvis/mac.lua`, then `jarvis-mac reload` |
| Jarvis's personality and rules | `~/.config/jarvis/persona.md` |
| Voice shortcuts ("open X" → command) | `~/.config/voice-command/shortcuts.md` and `fast.tsv` |
| Which terminal agents open in | `JARVIS_TERMINAL="ghostty"` (or `iterm`, `terminal`) in kit.env; unset = Ghostty if installed, else iTerm, else Terminal |
| The Mac's voice (until Kokoro is downloaded) | `JARVIS_MAC_VOICE="Daniel"` in kit.env (`/usr/bin/say -v '?'` lists them) |
| Speech-to-text model and language | `JARVIS_STT_MODEL`, `JARVIS_STT_LANG` in kit.env |
| The HUD | `jarvis-theme island` (default), `overlay` (full-screen reactor while Jarvis is active), `on` (behind your windows) |
| What runs when | `systemctl --user list-timers`; the agents are in `~/Library/LaunchAgents/com.jarvis.*.plist`, logs in `~/.local/state/jarvis/logs` |
| The Hammerspoon code | `~/.hammerspoon/jarvis/*.lua` (plain Lua: change it, or ask Jarvis to) |

**Focus mode and Do Not Disturb.** macOS gives programs no switch for Focus. `jarvis-focus` hides your distracting
apps and keeps Jarvis quiet by itself; to have it switch macOS's Focus too, make two Shortcuts in the Shortcuts app,
each with the single action "Set Focus": **Jarvis Focus On** (turn Do Not Disturb on) and **Jarvis Focus Off**.

**Safety switches.** `jarvis-ctl pause` stops every Claude call Jarvis makes. `⌃⌥.` stops it talking.
`⌃⌥⇧P` turns the wake word and gestures off. `jarvis-kit uninstall` removes the kit, takes its line out of
`~/.hammerspoon/init.lua` and its hooks out of `~/.claude/settings.json`, and restores what it replaced.

## What isn't on a Mac yet

- **Discord DM alerts and replies** (`jarvis-discord`, `jarvis-reply`): they drive the Discord window key by key on Omarchy.
- **The crash fixer** and the **task bar widget**: Omarchy-specific.
- **The wake word** ("Hey Jarvis") and **hand gestures** install but are experimental: they run in the background
  outside Hammerspoon, so macOS asks for the microphone / camera for the Python that runs them, and that prompt
  doesn't always appear for a background job. Hold-to-talk needs neither.
- **Routines that watch Documents, Desktop or Downloads**: macOS protects those folders. If such a routine never
  fires, add `/opt/homebrew/bin/bash` under System Settings > Privacy & Security > Full Disk Access.
- **Battery temperature** in the HUD numbers (always 0).
- Jarvis Chat's microphone button (use `⌃⌥V`, or the Mac's own dictation with Fn Fn).

## When something is off

```sh
jarvis doctor                 # checks Homebrew tools, Hammerspoon, the three permissions, the schedule, the hooks
jarvis-mac errors             # anything in Jarvis's Hammerspoon code that didn't load
jarvis-mac reload             # reload Hammerspoon's config
tail -50 ~/.local/state/voice-command/log.txt     # what the voice heard and did
```

The Hammerspoon console (menu bar icon > Console) shows errors as they happen. Paste any of it into a Jarvis chat
and ask it to fix it: it can edit its own Lua and scripts, and the kit's rules have it push the fix back.

## For whoever maintains the kit

- `modules/mac/` is added by itself when `install.sh` runs on macOS. `home/` is always installed, `home-<module>/`
  only with that module; `skip` lists files of the other modules that are left out; `PARITY.tsv` classifies every
  script, and `tests/mac.sh` fails when one is missing from it.
- On a Mac the first line of each installed script points at `~/.local/share/jarvis/mac/jrun`, which puts
  Homebrew's GNU tools and the stand-ins in `mac/shims/` on PATH and runs the script with Homebrew's bash. The rest
  of the file is untouched, so one script serves both systems.
- Schedules stay in the unit files under `~/.config/systemd/user`; `mac/launchd.py` turns them into LaunchAgents and
  the `systemctl` stand-in loads them. Add a timer the usual way and it works on both.
- Edits to shared scripts for the Mac are guarded so Omarchy behaves exactly as before; `tests/mac.sh` section 11
  checks a Linux install is byte-identical to the kit.
- `tests/mac.sh` runs on Linux (pretend Mac, fakes for Mac-only commands, Hammerspoon mocked with the `lupa` Python
  package). `.github/workflows/mac-smoke.yml` runs the real installer on a macOS runner when started by hand.
