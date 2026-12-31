# Jarvis for Mac

Jarvis runs on macOS as well as on Omarchy. It is the same Jarvis: you hold a key and talk (or type), it drives the
Mac, runs background jobs that report back by voice, gives you a morning brief and a day wrap, keeps a small task
list and runs long-lived Claude agents for your product repos. On a Mac it also gives you one place for everything
that is waiting on you, and recurring jobs you set up in a sentence.

This page is the install guide and the reference for what is different on a Mac. Everything Jarvis for Mac can do,
with who may use each thing and how it is checked, is in [MAC-CAPABILITIES.md](MAC-CAPABILITIES.md). What to say on day one is in
[FIRST-10-MINUTES-MAC.md](FIRST-10-MINUTES-MAC.md): Jarvis menu › Help › **Your First 10 Minutes**, or `jarvis tips`.

![The island under the notch, showing what needs you, a job running and the next meeting](img/mac/island.png)

**Status: new.** It is in daily use on a real Mac (Apple Silicon), and everything that can be checked off a Mac is
tested too (`tests/mac.sh`: the installer, every script, the schedule, the hooks, and the Hammerspoon code against a
mock and against the source of Hammerspoon 1.1.1, the version Homebrew installs). It has not been tried on many
different Macs yet, and the pictures on this page are drawn from the code, not photographed. The first-run checklist below is that test:
if a step doesn't do what it says, tell Jarvis ("the island didn't appear, fix it") or paste the line into a Jarvis
chat. Fixes go back into the kit for everyone.

## How it fits together

| On Omarchy | On a Mac |
|---|---|
| Hyprland keys (`~/.config/hypr/jarvis-kit.lua`) | **Hammerspoon**, a free Mac automation app: `~/.hammerspoon/jarvis/keys.lua` |
| HUD and bar panel (Omarchy shell plugins) | The **island** under the notch, the **Jarvis menu** in the menu bar (a dot in two rings), the **Needs you** tray and the set-up window (also Hammerspoon) |
| `hyprctl`, `omarchy ...` to drive the desktop | **`jarvis-mac`**: windows, apps, buttons and menus inside apps, keys, volume, screen |
| systemd timers and services | **launchd** agents, made from the kit's own unit files (`systemctl --user ...` works the same) |
| Superwhisper for speech to text | **whisper.cpp** on the Mac itself (or the **TypeWhisper** app, or a `superwhisper` command if you have one) |
| Kokoro voice | Kokoro once downloaded; until then the Mac's built-in voice |
| Jarvis Chat (Qt) | The same app, built with Homebrew's Qt |
| Alt+Tab switcher, swipes, Super+arrows | Not installed: macOS has its own (optional window snapping, below) |

The scripts in `~/.local/bin` are the same files as on Omarchy wherever that is possible (`modules/mac/PARITY.tsv`
lists every script: shared, with a Mac version, or left out, and why). Jarvis is still text files in your home
folder: you can read and change all of it, and so can Jarvis.

## Install

You need macOS 13 or newer, a Claude account with Claude Code, and about half an hour, most of it waiting for
downloads.

Everything below is typed into **Terminal**: press `⌘Space`, type Terminal, press Return. Paste one grey box at a
time and press Return.

**1. Homebrew** (the standard way to add command-line tools on a Mac). If `brew --version` prints a version, skip
this.

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

It asks for your Mac's password (nothing shows while you type: that is normal), then says Press RETURN. The first
time it also fetches Apple's command-line tools, which takes a few minutes.

**You should see:** "Installation successful!", and the "Next steps" lines it prints, if any, to paste so `brew` is
on your PATH.

**2. Claude Code**, signed in.

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

```sh
claude auth login
```

Your browser opens: sign in with your Claude account there. (If Terminal can't find `claude`, open a new Terminal
window and try again.)

In a hurry? Skip this step: the Jarvis window in step 4 has a button that installs Claude Code and signs you in.

**3. Get the kit and install.**

```sh
brew install gh && gh auth login
```

`gh auth login` asks four things: choose **GitHub.com**, **HTTPS**, **Yes**, and **Login with a web browser**; it
shows a code to type into the page that opens.

```sh
gh repo clone Revenue-Precision/jarvis-kit ~/Work/jarvis-kit && cd ~/Work/jarvis-kit
```

```sh
./install-mac.sh
```

Not on the team that makes Jarvis? You don't need `gh` or a GitHub account: download it with
`git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit`, then run `./install-mac.sh` the same way.
What a first install switches on, and the switch for each, is in [OUTSIDE-INSTALL.md](OUTSIDE-INSTALL.md).

`install-mac.sh` installs what is missing with Homebrew (bash 5, GNU tools and a current python3 for the kit's scripts, jq, sox,
whisper.cpp, cmark-gfm, glow, and the Hammerspoon app), then runs the normal installer: it asks your name and one
line about you, installs, downloads the voice and the speech model, offers to build Jarvis Chat, and runs the
doctor. The Jarvis window opens at the end.
`./install-mac.sh --check` only lists what is missing; `./install.sh --dry-run` shows everything the installer would do.

**You should see:** "Done." and a short "Next" list. Your own shell, bash and tools are left as they are; the
installer only adds one marked line to `~/.zprofile`, and to the file bash reads when Terminal opens (the first of
`~/.bash_profile`, `~/.bash_login`, `~/.profile`), so Terminal finds Jarvis's commands (`jarvis`, `jarvis-mac`,
`jarvis doctor`, `jarvis-agents`, `systemctl`) whichever of the two shells it runs. Open a new Terminal window to use
them.

**You will also see:** macOS saying "Background Items Added" a few times, with names like `jarvis-night`,
`brief-watch` or Hammerspoon. That is Jarvis's schedule: the morning brief, the nudges, the night run. Leave them on.
They are listed under System Settings › General › Login Items (called Login Items & Extensions on macOS 15), and
`systemctl --user list-timers` shows what runs when.

**4. Allow three things.** A window called **Jarvis** opens by itself when the install has finished (if it doesn't:
`jarvis setup`). It lists what macOS has to allow, each with a button, and ticks each one the moment it is allowed.

![The set-up window: three things to allow, thinking, hearing and speaking, and four keys to try](img/mac/welcome.png)

| Permission | What Jarvis uses it for |
|---|---|
| **Accessibility** | Moving windows, pressing buttons and filling fields inside apps, typing for you |
| **Microphone** | Hearing you while you hold the talk keys |
| **Screen Recording** | "Look at this" (a picture of the window in front, only when you ask) |

macOS lists all three under **Hammerspoon**, the free app Jarvis runs in. The first time Hammerspoon starts, macOS
may ask "Hammerspoon is an app downloaded from the Internet. Are you sure you want to open it?": click **Open**.
Hammerspoon then lives in the menu bar as a small hammer, next to Jarvis's J. You only need the J. If a window called
Hammerspoon Preferences shows up, close it: the Jarvis window has the same button.

The first click on a button brings up macOS's own question. For the microphone that is a plain Allow. For
Accessibility and Screen Recording the question has an **Open System Settings** button: click it, switch
**Hammerspoon** on in the list, and give your password or Touch ID if asked. Once macOS has asked, the button in the
Jarvis window says Open System Settings and takes you straight to that list. When you allow Accessibility, Jarvis
restarts Hammerspoon by itself (macOS needs that), and the window comes back with the tick. For Screen Recording
macOS offers "Quit & Reopen": say yes. The first time Jarvis scripts an app (Spotify, Terminal) macOS asks once more
("Hammerspoon wants to control ..."): allow it.

The same window has **Install…** and **Sign In…** for Claude if you skipped step 2, and **Download** buttons for the speech-to-text
model (about 150 MB) and for Jarvis's own voice (340 MB; until then it uses your Mac's voice). The speech model
understands many languages; for better accuracy at the cost of speed, set `JARVIS_STT_MODEL="small"` (or
`large-v3-turbo`) in `~/.config/jarvis/kit.env` and run `jarvis-kit setup-stt`.

**Jarvis mishears you?** Run `jarvis setup-typewhisper`. It installs [TypeWhisper](https://github.com/TypeWhisper/typewhisper-mac)
(free, open source, macOS 14 or later) and has Jarvis use it. In TypeWhisper, allow the microphone, pick an engine and
download its model: Parakeet is a good first choice, Whisper Large v3 Turbo knows more languages, and both run on the
Mac. Words it keeps getting wrong go in its Dictionary. It also dictates into any app with its own key. If it isn't
open, Jarvis opens it; if it doesn't answer, Jarvis uses whisper.cpp as before.

**You should see:** a **dot in two rings** in the menu bar. Click it for the Jarvis menu. Can't see it? On a MacBook with a
notch macOS hides icons that don't fit in the menu bar: quit an app or two that has an icon up there. Meanwhile
`⌃⌥H` and `jarvis setup` work without it. (Jarvis also sets Hammerspoon to open at login, once, because it lives
there; `autoLaunch = false` in `~/.config/jarvis/mac.lua` leaves that alone.)

**5. Notifications with buttons** (optional). The first time Jarvis sends a notification macOS asks whether
Hammerspoon may: click Allow. Jarvis puts Approve, Reject or Join on some notifications. macOS only shows those
buttons on notifications that stay on screen: System Settings › Notifications › Hammerspoon, and choose **Alerts**
(macOS 13 and 14) or **Persistent** (macOS 15). With the other style nothing is lost: *Needs you* (`⌃⌥N`) always has
the buttons.

**6. Check everything.** Jarvis menu › Help › **Check Jarvis**, or:

```sh
jarvis doctor
```

**You should see:** "All good.", or a numbered list of plain fixes.

## Coming from Omarchy: bring your own Jarvis, for you only

If your Jarvis ran on an Omarchy laptop, ask it there to export itself for the Mac: it writes one folder (or a
`.tar.gz` of it) with your own agents' scripts and schedules, your settings, persona and names, your agents' briefs,
your Claude Code subagents, skills and memory notes, and a `README-FOR-MAC.md` that explains the rest. Secrets are
left out. Copy the file to the Mac yourself (a USB stick, or `scp` over your own network), not by email or chat.
Then install and bring it in, in one go:

```sh
./install-mac.sh --import ~/Downloads/jarvis-mac-export.tar.gz
```

Or, on a Mac that already has Jarvis: `jarvis-import ~/Downloads/jarvis-mac-export.tar.gz`. Start with
`jarvis-import --dry-run …` to see what it would do.

It stays yours: everything goes into your own home folder, readable by you only, and nothing of it goes into the
shared kit. What it does:

- **Settings:** your `kit.env` values are merged in (the Mac keeps its own modules and Mac paths, and your comments
  stay); persona, names, agents, backlog, release and MCP settings are copied. A file the Mac has its own version of
  (such as `focus-distractions`, with Mac app names) stays the Mac's, with yours beside it as `<file>.omarchy`.
  Anything it replaces is kept as `<file>.before-import-<time>`.
- **Your agents:** their briefs go to your briefs folder; your own scripts go to `~/.local/bin`, set up to run on a
  Mac; your own schedules go in place but are **not switched on** (see Moving your agents, below).
- **The kit's own scripts are never replaced** (the Mac has its own versions). Your copy of one that differs from the
  kit's is kept aside for you to look at.
- `/home/<you>/` in your files becomes your Mac home folder; links in the export are left out; nothing from it is run.
- **The Crew app**, if you built it (it showed your agents at a glance): its blocks (which agent sits in which group)
  go into `~/.config/jarvis/agents-view.json`, yours only, so Jarvis Chat's Agents tab groups your agents the way the
  app did. The look isn't changed: the tab starts in Plain, and the app's dark look is HUD, one click away in the tab's
  Plain | HUD switch. The app itself doesn't need building on the Mac.

The report it prints (also saved under `~/.local/share/jarvis/imported/`) ends with what is still to do: tokens
marked `<SET ON MAC>`, `secrets.env`, signing in to `gh`, `vercel` or `gcloud` again, and the porting guide for the
rest (open a Jarvis session and ask it to carry on from `README-FOR-MAC.md`).

**Moving your agents.** Your own agents come across switched off, so nothing runs twice. Move them one at a time:
first switch the agent off on Omarchy (Jarvis Chat › Agents there, open it, Switch off; or
`systemctl --user disable --now jarvis-<name>.timer`), then switch it on here: Jarvis Chat › Agents, open the agent,
**Switch On** (or `jarvis-agents enable <id>`; the import report lists each one's id). Anything that sends email,
posts or merges code must run on one machine only, which is why the Switch On button reminds you of the other
computer. To move an agent back, do the same the other way round (Switch Off here, or `jarvis-agents disable <id>`).

## First-run checklist

Do these once, in order. Each line says what should happen.

1. Click the **J** in the menu bar. *The Jarvis menu opens: Needs You, Type to Jarvis…, Sessions, Agents, Jobs, Routines, Set Up Jarvis….*
2. Press `⌃⌥H`, type `open Safari`, press Return. *A black island appears under the notch with “open Safari”, Safari opens, Jarvis says so.*
3. Hold `⌃⌥V`, say "put this on the left half", let go. *The island says "Listening…" the moment the keys go down, then shows your words; the window moves.*
4. Press `⌃⌥.` while Jarvis is talking. *It stops at once.*
5. Press `⌃⌥L` in any window. *"Looking at …" in the island, then a short spoken answer about what's on screen.*
6. `⌃⌥H`, then `research the three best standing desks under 500 and report back`. *"On it." Later: a spoken result, and the job under Jobs in the menu.*
7. In a terminal run `claude` and ask it to run a command it must ask permission for. *The island says "1 needs you" and a 1 appears beside the J; `⌃⌥N` opens the tray with that session and an Open Session button.*
8. `jarvis-routine add "every weekday at 9, tell me what's on my calendar today"`. *"Routine added: ..."; it shows under Routines in the menu.* Then `jarvis-routine add --template inbox-digest`. *"Agent switched on: Newsletter and notification digest. Weekdays at 17:00."; in Jarvis Chat, Agents › New Agent… shows it as On.*
9. In Notes, with a note open: `jarvis-mac ui`. *A numbered list of the window's buttons and fields.* Then `jarvis-mac menu "File > New Note"`. *A new note, and your pointer didn't move.*
10. Put an app in full screen and hold `⌃⌥V`. *The island still appears.* (If it doesn't: Hammerspoon's Dock icon is on; `jarvis doctor` says how to switch it off.)
11. While the island shows a count (step 7), click the menu bar icon nearest to it, then the island itself. *The icon's menu opens as usual; the island opens Needs you. On a screen without a notch, every icon above the capsule works. On a notch with an icon right beside the notch, the chips sit in a capsule under the notch, not on the icon.*

## Keys

The Jarvis modifier is **Control + Option** (`⌃⌥`).

| Keys | What it does | Think of |
|---|---|---|
| `⌃⌥V` (hold) | Talk: speak, let go | Voice |
| `⌃⌥H` | Type to Jarvis | "Hey Jarvis" |
| `⌃⌥L` | Look at this window | Look |
| `⌃⌥N` | Needs you | Needs you |
| `⌃⌥.` | Stop talking | `⌘.` stops things on a Mac |
| `⌃⌥⇧M` | Mute or unmute the voice | Mute |
| `⌃⌥⇧P` | Camera and mic listening off or on (wake word, gestures) | Privacy |

None of these is a key that macOS, Rectangle or Magnet uses out of the box. A key that is already taken on your Mac
(by macOS, or by your own Hammerspoon setup) is left alone: the Jarvis menu lists the keys as they are under
**Settings › Keyboard Shortcuts**, and says when one couldn't be set. So does `jarvis-mac keys`.

To change a key, hold a single key to talk (`holdKey = "rightalt"` is Right Option), or switch on window snapping
(`⌃⌥` + arrows): Jarvis menu › **Settings › Advanced › Edit Settings**. That opens `~/.config/jarvis/mac.lua` in your text
editor; the lines explain themselves, and updates never touch the file. Then **Settings › Advanced › Reload Jarvis**.

## The island, the menu and the look

The **island** grows out of the notch: the same black, flush with the top of the screen. While Jarvis listens it
shows a live level, the time and your words as you say them; while it works, a spinner, a stop button and what it is
doing ("Looking at Safari…"); when it answers, the answer in up to two lines and a tick when it is done. When nothing is
happening it keeps to two small chips either side of the notch: how many things need you (orange, the only colour)
and the next meeting, focus time left or jobs running. Nothing needs you and no meeting soon: no island. Click it for
*Needs you* (or, when nothing does, what Jarvis last said); right-click to stop it talking. It shows over full-screen
apps too, where it keeps the chips to itself and appears only while Jarvis is active. On a screen without a notch it is
a dark capsule just under the menu bar.

The island keeps out of the menu bar's way. Only the island itself takes clicks: a click beside it, or on the menu bar
above a capsule, goes where it would without Jarvis. On a notch, when something is already where the two chips would
go (the menus of the app in front on the left, a menu bar icon on the right, Jarvis's own included), the chips move
into a small capsule under the notch. While Jarvis listens, works or answers, the island does cover the menu bar either
side of the notch for those few seconds.

![The island while Jarvis listens](img/mac/island-listening.png)

The **Jarvis menu** is the dot in two rings in the menu bar; a small dot on its corner means something needs you (the
menu says how many). It has Needs You…, Type to Jarvis… and Jarvis Chat; your sessions, agents, jobs and routines;
**Today** (focus, Where Was I?, Look at This Window, the briefs); the same switches as Jarvis Chat's Controls (voice
replies, wake word, task nudges); **Stop** (Stop Talking, Stop Everything Now…); This Mac; Set Up Jarvis…, Settings and
**Help** (Your First 10 Minutes, this guide, Check Jarvis); About Jarvis and Quit Jarvis. Anything that can't be undone
(deleting a routine, stopping everything) asks first.

Everything follows your Mac: light or dark, and the switches under System Settings › Accessibility (Reduce Motion
stills the animation, Increase Contrast and Reduce Transparency make the island solid with a clear edge).

## Needs you

One list of everything that is waiting on you, in two parts: **Waiting on you** (permissions, approvals, agents'
questions) and **Updates** (failed and finished jobs, pull requests). It drops from the notch with `⌃⌥N`, or by
clicking the island when it shows the orange hand. In it: `↑` `↓` choose a row, Return opens it (its session, report or
pull request), `⌘↩` does its main button (Allow Once, Approve), esc closes it. Return never answers anything, so a
stray Return from a glance can't run a command or send an email. The ⋯ menu dismisses all the updates at once.

![The Needs you tray: an approval, a session, a failed job and a pull request, each with its buttons](img/mac/needs-you.png)

| On the list | Where it comes from |
|---|---|
| **Wants your OK** | Jarvis or an agent wants your OK before it sends, buys or deletes something (`jarvis-approve`). Approve or Reject; nothing goes out without a yes. With `--file` or `--attach` the card names each file with its size and has **Open** and **Show in Finder**, so you can check the real draft or PDF first (a program is only ever shown in Finder, never opened) |
| **Decision** | An agent stopped because the call is yours |
| **Claude Code session** | A session asked permission or a question, or finished a long piece of work |
| **Job failed / Job finished** | Background jobs, with their report |
| **Pull request** | Pull requests your agents opened (work module) |

From Terminal or the voice: `jarvis-needs`, "what needs me?", "approve it".

Jarvis knows about your Claude Code sessions through hooks the installer adds to `~/.claude/settings.json` (your
own settings and hooks are left as they are; `./install.sh --no-claude-hooks` skips this). `jarvis-sessions` lists
every session with what it's doing; `jarvis-sessions open <id>` brings its terminal forward, or resumes it.

### On the desktop: the Needs You widget

Off until you install it. It puts the same list on your desktop and in Notification Center, as a macOS widget:

```sh
jarvis-widgets install
```

Then right-click the desktop › **Edit Widgets** › search for **Jarvis**, and drag the size you want: small (how many,
and the first one), medium (the first three, each with its main button) or large (six, with Dismiss).
A button does what the same button does in the tray. A click on a row opens where that item lives in Jarvis Chat:
a session's own conversation, an agent's chat, or a new chat that carries on from a job's report. A click anywhere
else opens Jarvis Chat's For You view. `jarvis-needs show <id>` does the same from Terminal. What isn't in Jarvis Chat
opens where it is: a session that runs in a terminal, a pull request in the browser.

When the kit has a ready-made app that Apple has checked, `jarvis-widgets install` downloads it and needs nothing
else. Until then (and with `jarvis-widgets install --build`) it builds the app on your Mac, which
needs Xcode, `xcodegen` (`brew install xcodegen`) and a signing certificate. A free Apple ID gives you one:
Xcode › Settings › Accounts › add it › Manage Certificates › **+** › Apple Development. With more than one
certificate, put `JARVIS_WIDGETS_IDENTITY="<its name or SHA-1>"` in `~/.config/jarvis/kit.env`.

`jarvis-widgets status` says whether the app runs and how fresh the list is; `jarvis-widgets uninstall` removes it.
A small app without a window (Jarvis Widgets, in `~/Applications`) keeps the list fresh, because a widget may not
run commands itself. The sources are in `modules/desktop/apps/jarvis-widgets`.

## Jarvis on your phone: `jarvis-remote`

A web page for your iPhone (or any browser you own) that works your Mac's Jarvis while you are away from it. Off until
you switch it on.

    jarvis-remote on        # starts the page, publishes it to your Tailscale network, shows the address and a code
    jarvis-remote pair      # a new 6-digit code for another phone (10 minutes, one phone)
    jarvis-remote status    # on or off, the address, the paired phones
    jarvis-remote forget <id>|all
    jarvis-remote shell-code  # only with JARVIS_REMOTE_SHELL=1: a code that opens the phone's shell for 15 minutes
    jarvis-remote off

On the phone: switch Tailscale on, open the address, type the code, then Share › Add to Home Screen. It opens like an app.

What it does:

- **Answers what waits on you.** Every approval, permission request and decision from the Needs You list, with its own
  buttons (Approve / Reject, Allow Once / Deny). A draft that waits for your OK can be read first.
- **Hands Jarvis work.** What you type becomes a background job (`jarvis-do`); its report shows up on the page when it
  is done. "Tell" on a running session sends that session a message instead.
- **Shows what is running** (jobs and Claude sessions), a job's last steps, and stops a job.
- **Shows the Mac's screen**, a new picture every few seconds, only while you watch. Never while the Mac is locked.
- **Stops everything** (in `···`): every running job and agent now, and nothing new starts until you let it carry on.
- **Chats.** Every Claude session on the Mac, open ones first. Open one to read the end of its conversation (what you
  said, what Claude said, one quiet line per tool it used) and to reply from the bar at the bottom. A session that is
  waiting on a question says so and can't be answered from here (a permission shows under Now); a session that has
  ended carries on as a background job that first reads the end of it. Tool results and Claude's thinking never reach
  the phone. Jarvis Chat's own conversations are listed too, marked "Jarvis Chat": a reply goes to the conversation's
  session when it is running and otherwise carries on as a job (it shows up under Now, not in the app's window); one on
  ChatGPT or Gemini can only be read. `JARVIS_REMOTE_JARVIS_CHAT=0` leaves them out.
- **Agents.** The scheduled agents (state, last and next run, what the last run said), the product agents and your
  routines. Open one to read its log and your chat with it, tell it something, run it now, or switch it on or off
  (switching on asks first: it may still run on another computer).
- **Control.** The switches (voice, wake word, gestures, battery saver, nudges, quiet mode), a check for kit updates, a
  health check, and Update now (asks first). Never the switches that let Jarvis send mail or trust folders.
- **Shell (off).** With `JARVIS_REMOTE_SHELL=1` in `kit.env`, the Control tab gets a shell: type a command, read what
  it printed. It stays locked until you run `jarvis-remote shell-code` on the Mac and type its six digits on the phone
  (once, 10 minutes); it then stays open for 15 minutes, and every command is written in Jarvis's log
  (`remote-shell`). Runs as you, in your home folder, 60 seconds at most.

What it needs: [Tailscale](https://tailscale.com) on the Mac and the phone, signed in to the same network, with MagicDNS
and HTTPS Certificates on (Tailscale admin console, DNS page). `jarvis-remote on` says which of these is missing.

How it is kept yours:

- The page listens on the Mac itself only (127.0.0.1). The way in is Tailscale Serve, which reaches devices on your
  Tailscale network and nothing on the internet. It never uses Tailscale Funnel.
- A device on the network still gets nothing until it is paired with a code shown on the Mac. A code works once and
  ends after five wrong tries. The phone gets a key; Jarvis keeps only its fingerprint, and the key only works for the
  Tailscale account that paired it.
- `jarvis-remote on` and `pair` are yours to run: a Claude session is refused, the same way a session can't allow its
  own permission request.
- The phone never names a file: a conversation is found from its session's id, a report from its item. It runs Jarvis's
  own commands only from a fixed list (each with its arguments checked, no program or path of the phone's choosing), and
  asks again on the phone before anything that can't simply be undone. The one exception is the shell, which is off
  unless you switch it on and then needs its own code from the Mac each time. What it did is in Jarvis's log
  (`remote-paired`, `remote-answered`, `remote-asked`, `remote-control`, `remote-shell-open`, `remote-shell`).
- Settings in `kit.env`: `JARVIS_REMOTE_SCREEN=0` never shows the screen, `JARVIS_REMOTE_ASK=0` lets the phone answer
  and stop but not hand over new work or message a session, `JARVIS_REMOTE_CONTROL=0` lets it read chats and agents but
  not run Jarvis's commands, `JARVIS_REMOTE_SHELL=1` switches the shell on (off otherwise), `JARVIS_REMOTE_PORT` and `JARVIS_REMOTE_HTTPS_PORT` change the ports
  (8791 on the Mac, 8443 on your Tailscale address).

For a full conversation with one Claude session from the phone, Claude Code has its own way: start the session with
`claude --remote-control` (or run `claude remote-control` in a project) and open it in the Claude iPhone app or at
claude.ai/code. The two go together: Claude's remote control is one session's conversation; this page is everything
around the sessions.

The look (for whoever changes the page, `~/.local/share/jarvis/remote/index.html`): the black island from under the
Mac's notch sits at the top and is the one place Jarvis talks back; what waits on you is a sheet with the question set
in the serif and two thumb-wide answers; everything else is plain rows with no boxes and no icons. One accent (blue)
for the answer that says yes, red only for no and stop, mono small caps for labels. Check a change on a 390 px wide
phone and on a desktop, light and dark.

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

### Ready-made agents (templates)

You don't have to describe the common ones. Jarvis comes with a list of agents for things people do most days;
switching one on takes a click or one command, and uses no AI to set up.

**In Jarvis Chat:** open **Agents** and choose **Templates** in the toolbar (next to Map, Cards and List). The page
shows every template as a card, under what it is for (Tasks, Email, Meetings, Your day, Clients and sales, Research,
Files and code). A card has the marks of the services the agent works with (Gmail, Slack, Google Calendar, GitHub,
your task list, the web), one line on what it does, when it runs, and whether it is on. One whose connection is
missing says "Needs Slack" in place of its times, and its mark is faded. Search finds a template by its name, what it
does or a service; the chips narrow the page to one kind, or to the ones that are on.

- **Switch On** starts it at its usual times, as it is.
- **Customise…** (or a click on the card) opens a sheet: what it does in full, what it never does, what it works
  with and whether each is connected (with **Connect…**), and then **Make it yours**: a name of your own, the times
  it runs, Saturdays and Sundays too, the folder it watches (for the folder one), and **Notes**: what to look at and
  how you like the report ("only the clients on my list, and lead with what costs money"). The notes go to the
  agent's job after the template's own instructions. They never change what it may do: a template's job still only
  reads, drafts and lists, whatever the notes say. On one that is already on, Save changes only what you changed;
  a new name or new notes don't restart its schedule.
- **Make Your Own Version…** starts a chat with Jarvis from that template, for when you want something it doesn't do.
- **Describe Your Own…** (at the end of the page, and New Agent while you are on the page) is the blank start: you
  tell Jarvis in the chat what the agent should do.

**New Agent…** on the Map, Cards or List still opens the short list as a sheet, with one Switch On button each. Esc
closes it; the arrow keys and Return work too.

**In Terminal** (and in the Jarvis menu under Routines › From a Template, which lists all but the folder one):

```sh
jarvis-routine templates                              # the list, and which are on
jarvis-routine templates slack-to-tasks               # one in full, with the words its job is given
jarvis-routine add --template slack-to-tasks          # switch it on, at its usual times
jarvis-routine add --template email-replier --at 07:30
jarvis-routine add --template quiet-clients --name "Monday pipeline" --note "Only the clients in my CRM export."
```

`--at "09:00, 14:00"` changes the times and keeps the days; `--calendar "Mon 09:00"`, `--every 2h`, `--weekends` and
`--watch FOLDER` (for the folder one) do the rest. Adding one twice makes no second copy: it says "Already on".
`jarvis-routine templates --check` also asks Claude Code which connections work (a few seconds). A template is an
ordinary routine once it is on: `jarvis-routine list | run | pause | resume | rm` and the Agents page treat it like
any other. `--lang pt` gives it its Portuguese name and "when". `--name` calls it what you like (on the Agents page
too) and `--note` gives its job your own notes, up to 600 characters; both also work on one that is already on,
and `--note ""` takes the notes away. The kit's own two (the morning brief and the day wrap) keep their name and job.

| Template | What it does | Runs | Needs |
|---|---|---|---|
| `slack-to-tasks` | What people ask of you in Slack becomes tasks on your list, with who asked and a link | weekdays 09:00, 13:00, 17:00 | Slack |
| `email-to-tasks` | What your email asks of you goes on your list, most urgent first | weekdays 08:30, 14:30 | Gmail |
| `follow-up-chaser` | Emails you sent that got no answer, with a draft nudge for each | weekdays 10:00 | Gmail |
| `email-replier` | Draft replies to the mail waiting on you. You read them and press send | weekdays 08:00, 14:00 | Gmail |
| `inbox-digest` | One short digest of the day's newsletters and automatic notifications | weekdays 17:00 | Gmail |
| `invoices-receipts` | The week's invoices and receipts from your email: who, how much, due when | Mondays 09:00 | Gmail |
| `renewals-watch` | Subscriptions, trials and contracts about to renew, before they charge you | Mondays 09:45 | Gmail |
| `call-report` | After your meetings, the call report: who was there, what was decided, who does what next | weekdays 12:30, 17:30 | Google Calendar |
| `meeting-prep` | A short prep note for each of the day's meetings | weekdays 07:45 | Google Calendar |
| `calendar-check` | A week ahead: clashes, days with no break, meetings with no link, unanswered invitations | weekdays 16:30 | Google Calendar |
| `meeting-actions` | The action items from the day's meeting notes, added to your list | weekdays 18:15 | Claude Meetings |
| `morning-brief` | The kit's own morning brief (this only switches it on or shows that it is on) | first unlock after 07:00 | |
| `day-wrap` | The kit's own end-of-day wrap, with the week in review on Fridays | weekdays 18:00 | |
| `weekly-review` | The week on one page: what got done, what is still open, who is waiting on whom, next week | Fridays 16:00 | Google Calendar |
| `slack-catch-up` | What you missed in Slack: decisions, questions for you, and what can wait | weekdays 11:30, 16:30 | Slack |
| `quiet-clients` | The clients and prospects you have not heard from in a while, and a line to pick each thread up with | Mondays 09:30 | Gmail |
| `meeting-background` | The afternoon before: a short background, from public pages, on the people and companies you are meeting for the first time | weekdays 16:45 | Google Calendar |
| `topic-watch` | What is new on the topics you name in its notes, with links | Mondays 08:15 | |
| `competitor-watch` | What the companies you name in its notes announced, changed or priced this week | Mondays 08:30 | |
| `folder-summary` | When a file lands in a folder you choose: what it is and what matters in it | when a file arrives | a folder |
| `prs-waiting` | Pull requests waiting for your review, and yours that are stuck | weekdays 09:15 | GitHub (`gh`) |
| `drive-digest` | The documents that changed or were shared with you in Google Drive since yesterday | weekdays 08:45 | Google Drive |
| `issues-triage` | The GitHub issues assigned to you or mentioning you, in the order to deal with them | weekdays 09:30 | GitHub (`gh`) |
| `ci-failures` | The builds and checks that failed in your repositories, with the likely cause | weekdays 08:50 | GitHub (`gh`) |

The two watches take what to watch from the notes: switch one on from Customise… with its topics or companies
written there (`--note "Topics: ..."` in Terminal). With no notes they say so in their report and do nothing else.
They search and read public web pages, and are told not to sign in, fill in a form or post anywhere.

Where a call report gets its notes: it looks, in this order, at Claude Meetings (when that connector is on your
account), at Google Drive for the notes or transcript Google Meet saves, and at your email for a summary a
note-taker sent. With none of those it writes down who met and when, and says plainly that it found no notes; it
does not make up what was said. Reports are saved in `~/Work/briefs/call-reports/` (your briefs folder).

**What a template may do.** Every one of them reads, drafts and lists. None sends, posts, pays, deletes, answers
an invitation or changes a calendar by itself, and that isn't only a sentence in its instructions: its job is
refused those tools outright (`jarvis-do --deny`), whatever the text of the template, a message it reads or your
own Claude Code settings say. A draft waits in your Drafts for you to send. For an agent that should send after
asking you, describe your own in a sentence: that one goes through the ask-first path (`jarvis-approve`).

**Your own templates** go in `~/.config/jarvis/agent-templates.json` (the kit's own list is
`~/.local/share/jarvis/agent-templates.json`, replaced on every update). A new key adds a template, a key the kit
already has changes only the fields you give (its time, say), and `"hidden": true` takes one off the list.
`jarvis-routine templates --lint` checks the file. Your own templates get the same limits as the kit's.

Honest status: the list, the command, the Templates page and the picker are tested against stand-ins (a pretend
Mac, a pretend `claude`, and for the app a pretend `jarvis-routine` on Qt 6.4 under Linux), not yet on a real Mac,
and no template has run against a real Slack, Gmail, Calendar, Drive, GitHub or Meetings account. The eleven newer
ones (the weekly review down to the failed builds) have had their instructions checked by the kit's linter and their
limits by its tests; what their reports read like on real mail is not known yet. The names of the Slack and Meetings connectors and of their tools are the kit's best reading of how
Claude Code names claude.ai connectors; if yours differ, the agent's report says "Needs Slack: connect it in
Settings › Connections" even though it is connected. The names are in two places: each template's `tools` in
`agent-templates.json`, and `NEEDS` at the top of `jarvis-routine`.

## Controlling the Mac: `jarvis-mac`

`jarvis-mac help` lists everything. The voice and the quick box use it for you; jobs and agents can read apps with it.

```sh
jarvis-mac windows                      # what's open
jarvis-mac focus "Safari"               # bring a window forward
jarvis-mac tile left                    # left half (right, max, center, left-third, top-left, ...)
jarvis-mac ui                           # the front window's buttons and fields, numbered
jarvis-mac press "Send" Mail            # press one, without moving your pointer
jarvis-mac set "Subject" "Quote"        # fill a field
jarvis-mac check "Wi-Fi" "System Settings"   # tick a box (uncheck, choose "Format" "PDF", select role:Row#3)
jarvis-mac menu "File > Export as PDF…"
jarvis-mac wait window title:Export --timeout 10
jarvis-mac read                         # the text in the window; selection [set "text"] for what's selected
jarvis-mac type "Hello" --to Slack      # typed only if Slack is in front (--background sends it to Slack anyway)
jarvis-mac browser url | tabs | text | open https://example.com
jarvis-mac volume 30 · brightness +15 · dark toggle · media pause · audio out AirPods · awake on · wifi off · lock
jarvis-mac selftest                     # try each of these on this Mac, harmlessly, and say what works
```

`press`, `set`, `menu` and `read` go through macOS Accessibility, so your mouse and keyboard stay yours while Jarvis
works in an app; a small blue ring shows where it is acting. Apps that draw their own controls don't expose much:
there Jarvis falls back to `click`, `drag`, `scroll` and `type`, which do use the pointer and keyboard for a moment
(`screenshot` gives the window's frame and scale, and `click --in <window> X Y` clicks a point of that picture). There
is no second cursor. `type` and `key` with `--to <app>` refuse unless that app is in front, and a window too big to
list in three seconds comes back marked `"truncated": true` rather than holding everything up. An app is named by its
exact name for anything that changes something (`quit Code` never quits Xcode); `title:<words>` picks a window by
its title.

### Who may do what on your Mac

- `jarvis-mac` tells a model (the voice's quick brain, a background job, an agent, any Claude Code session) from you by
  its parent processes: a `claude` among them. Claude Code's own permission rules are the hard limit for the voice and
  for jobs; this is the second line.
- A model can't run `jarvis-mac hs` (Lua inside Hammerspoon), `browser js` or `standdown`, can't type, press keys or
  paste into a terminal, and needs your OK in Needs You to force-quit an app.
- Everything a model changes shows a line in the island ("Job 0101: pressing Send in Mail") and is logged in
  `~/.local/state/jarvis/logs/mac-actions.log` (Jarvis menu › This Mac › What Jarvis Did on the Mac).
- One model drives windows and keys at a time: another one gets exit code 3 ("try again in a moment"), and so does one
  that would type or click while you are typing or moving the pointer.
- The stop key (`⌃⌥.`) keeps models' hands off the Mac for a minute; Jarvis menu › This Mac › Hands Off the Mac for a
  Minute, or `jarvis-mac standdown [seconds|off]`, does it by hand.

## Jobs, agents and sessions

- **Jobs** (background work, started by voice, by a routine or from Jarvis menu › Jobs › New Job…): each one in the
  menu can be followed (Show Progress, `jarvis-jobs log <id>`), stopped (Stop This Job, `jarvis-jobs stop <id>`: its
  repository is put back as it was) or tried again (Try Again, `jarvis-jobs retry <id>`). A job that was running when
  the Mac restarted shows as lost. Stop Everything Now pauses Jarvis and stops the running jobs; a job refused while
  Jarvis is paused is "skipped", not failed.
- **Answering Claude Code from Needs You:** when a session asks to run something, Needs You shows exactly what will run,
  with Allow Once, Deny and Open Session. Answer there or in the terminal: the first answer wins, and a late answer
  never overrides yours. Allow is for this one time only. Background jobs aren't asked this way unless you turn on
  Jarvis menu › Settings › Answer Permissions in Needs You › for Background Jobs Too
  (`jarvis-ctl set tray-permissions-jobs on`). The voice can answer only when exactly one request is waiting.
- **Approvals:** a job that must ask you first (`jarvis-approve`) waits up to four hours; it checks in every nine
  minutes so Claude Code doesn't cut it off, and the question keeps its place in Needs You.
- **Agents:** Jarvis menu › Agents › an agent › Give It a Task… (or "have the site agent fix the footer"). If you have
  the agent's own session open, a background run works on a copy of it. On a Mac an agent can ask you through Needs You.
- **Sessions:** Jarvis menu › Sessions lists every Claude Code session on the Mac, including background ones
  (`claude --bg`). Send a Message… reaches Terminal and iTerm sessions in their own tab without bringing them forward;
  other terminals only when that session's own window is in front (otherwise the message goes on the clipboard), and
  never while the session waits on a question.
- Every Claude session on the Mac reads `~/.config/jarvis/mac-rules.md` (linked from `~/.claude/CLAUDE.md`): the
  `jarvis-mac` tiers, never typing into a terminal, asking with `jarvis-approve` before anything irreversible.
- **Which model does a job:** every job runs on Claude Opus unless you switch model routing on
  (`jarvis-models set routing on`). Then each job is judged by what you asked: lighter work goes to a lighter model,
  and small things that use no tools can go to a model on the Mac itself (Ollama or LM Studio). A routine or an agent
  can be given its own model (`jarvis-models rule 'do:routine:*' balanced`). Your other AI tools can be connected
  too (`jarvis-models connect`: ChatGPT, Gemini, an API key): they take calls that only need an answer, which is
  also what keeps Jarvis answering while Claude is at its limit. Jobs that use tools stay on Claude. All of it, step
  by step: [MODELS.md](MODELS.md). The quick way to a model on this Mac: `jarvis-kit setup-local`.

## Your scheduled agents

Agents that run on a schedule (launchd on a Mac, made from their unit files) are in Jarvis Chat's **Agents** tab:
Jarvis menu › Agents › Show All Agents…, `jarvis agents`, or "show me my agents". Map, Cards or List, in the
**Plain** look (the app's own colours, light or dark) or the **HUD** look (dark, cyan, monospace): the switch is in the
tab, or say "agents theme HUD". Plain is the look everyone starts with, and nothing switches you to HUD by itself (not
an update, not `jarvis-import`; if the in-between version of the Agents tab had already switched you to HUD, you are
put back on Plain once); once you pick HUD, it stays. Click an agent for its last report, its questions, a chat with it, Run Now,
Talk to Agent and Switch Off.

- **What each agent works with:** in the Plain look on a Mac, an agent's row and card carry the marks of the
  services it works with (Gmail, Slack, Google Calendar, GitHub, the web, a folder), the ones its last run used
  first; its panel lists them by name under **Works with**, and the head of the page shows all of them (point at
  one and the agents that use it light up). A service that isn't connected is faded; a click on it in the panel
  opens Settings › Connections. `jarvis-agents list --json` gives the same as `tools` on each agent. Settings ›
  Connections shows each connection's own mark too, and lists every connector your Claude account has, not only
  Gmail, Calendar and Slack. The marks are their owners' trademarks, shown to say which service is meant (the
  drawings come from two CC0 icon sets; see `modules/desktop/apps/jarvis-chat/logos/README.md`).
- **The overview under the Map:** when the window has room left under your agents, three cards sit under the
  Map. **Needs you** lists the questions waiting for an answer, each with who asks; a row or its **Answer…**
  opens that question in the suggestions pane, where everything a yes would do is spelled out (nothing is
  answered from the card itself). **Coming up** is what runs next, the soonest first, with one that is running
  now at the top; a row opens that agent. **Works with** names every service your agents use, with its mark,
  how many agents use it and whether it is connected; point at one and those agents light up on the Map, click
  it (or **Connections…**) for Settings › Connections. While the cards show, the strip of marks in the head makes
  way for them. The Map never gives up a line for the overview: with less room the cards take two rows instead
  of three, and with none, or in a window too narrow for three cards, the page is as it was, marks in the head.
- **Switched off:** an agent that is installed but not running on its schedule here (one you brought from Omarchy,
  say) shows as switched off, with a **Switch On** button and a reminder to switch it off on the other computer first.
  Switch On makes its LaunchAgent; Switch Off (or "switch off the leads agent") removes it and the agent stays in the
  tab, switched off. Switching on is never done by voice: "switch on the leads agent" opens the tab.
- **Scheduled outside Jarvis's list:** an agent launchd runs from its LaunchAgent (loaded, on schedule) shows as on
  even when Jarvis's own list (`~/.local/state/jarvis/mac/units-enabled`) doesn't have it, with its next run from that
  LaunchAgent's schedule. `jarvis doctor` names such agents, with the command that hands them over to Jarvis without
  running anything (`systemctl --user enable <unit>`), so kit updates to their schedule reach them.
- **What an agent printed:** `jarvis-agents log <id>` (the log launchd writes, in `~/.local/state/jarvis/logs`).
- **Not the product agents:** those are one Claude per product repo (`jarvis-agent`, Jarvis menu › Agents › an
  agent). "My agents" usually means the scheduled ones, and every Claude session on the Mac knows the difference.

- **What waits for you:** the Agents menu has a line such as "2 Questions from Your Agents" when there is something.
  "How are my agents doing?" answers in one sentence (`jarvis-agents say`).
- **Suggestions:** Get Suggestions in the tab (or "review my agents", `jarvis-agents review`) has Claude read your
  agents, read-only (it runs no code and writes only its answer), and suggest small improvements. Approve one and a
  background job that runs no code and can't send changes only that agent's own brief (and its own script, for an
  improvement you approve yourself, when nothing else runs that script); skip it and it isn't suggested again for
  30 days. Anything that would send or message anyone, spend, delete, or names an address, a phone number or a web
  address becomes a question for you, and only Yes, Go Ahead (or the answer you pick) lets it happen. Connector tools
  (Gmail, Calendar and any other) count by what they do: one that sends, replies, posts, pays, deletes or publishes is
  a question too. A change to a brief is checked again once it is made, and undone (you are asked instead) when the
  brief now asks for something risky. These jobs and the quick chat don't take on your own allow rules from Claude
  Code's settings and get no connector tools. On weekdays at
  12:15 by itself: `systemctl --user enable --now jarvis-agents-review.timer`.
- **Chat replies never start anything on their own:** asking an agent something gets an answer. On its own a reply
  may change only that agent's brief; a job or a bigger change it proposes waits for your Yes, and so does a note for
  another agent unless you let notes go ahead (then a note that can't send, spend or delete is made at once).
- **Talk and Resume** open Claude in Terminal in its default permission mode, never auto: it asks you before it changes
  or runs anything. The quick chat runs in that mode too.
- Your blocks and the look are kept in `~/.config/jarvis/agents-view.json`; without Jarvis Chat, `jarvis-agents list`
  shows the same in Terminal.

## Settings and switches

Most settings can be changed without an editor: in Jarvis menu › Settings, by asking ("turn the island details off",
"make the talk key F5", "use the Daniel voice"), or with `jarvis-mac setting list | get | set | reset`. Choices are
kept in `~/.config/jarvis/mac-settings.json`. Keys, the island and the click ring change at once (a key that can't be
set keeps the old one, and the reply says why). `~/.config/jarvis/mac.lua` is your own file and wins: a setting it sets
can only be changed there. `jarvis-mac persona add "always answer in one sentence"` adds a rule for Jarvis.

| What | Where |
|---|---|
| Your name, voice, work settings | `~/.config/jarvis/kit.env`, then `jarvis-kit render` (it refills the files you haven't edited; next to one you edited it writes `<file>.kit-new`; kit.env keeps your comments) |
| Keys, hold-to-talk key, window snapping, the island, the click ring, focus length and music, the Mac voice | Jarvis menu › Settings, or `jarvis-mac setting set <name> <value>`; by hand: Settings › Advanced › Edit Settings (`~/.config/jarvis/mac.lua`), then Settings › Advanced › Reload Jarvis |
| Your own keys | `commands = { { key = "k", run = "open -a Slack", label = "Open Slack" } }` in mac.lua |
| Your own Lua | `~/.config/jarvis/mac.d/*.lua`: loads after Jarvis, and can add a `jarvis-mac` verb with `require("jarvis").api.add(...)` |
| Your own instant voice commands | `~/.config/voice-command/fast.d/*.tsv` (pattern, command, reply), read before `fast.tsv`; updates never touch them |
| Jarvis's personality and rules | `~/.config/jarvis/persona.md` |
| Voice shortcuts ("open X" → command) | `~/.config/voice-command/shortcuts.md` and `fast.tsv` |
| Where agents open | Jarvis Chat, as a chat (Talk to Agent, Resume Last Run, `jarvis-agent open`). `JARVIS_AGENTS_OPEN="terminal"` in kit.env puts them back in a terminal; `--terminal` on the command does it once |
| Which terminal agents open in | `JARVIS_TERMINAL="ghostty"` (or `iterm`, `terminal`) in kit.env; unset = Ghostty if installed, else iTerm, else Terminal |
| The Mac's voice (until Kokoro is downloaded) | `JARVIS_MAC_VOICE="Daniel"` in kit.env (`/usr/bin/say -v '?'` lists them) |
| What turns speech into text | `JARVIS_STT="typewhisper"`, `"superwhisper"`, `"whisper"` or `"hear"` in kit.env; unset = the first of these that is set up |
| Speech-to-text model and language | `JARVIS_STT_MODEL`, `JARVIS_STT_LANG` in kit.env |
| Which model takes which task (fast, balanced, deep, one on this Mac, your other AI tools) | `jarvis-models list`, `set routing on`, `local on`, `rule`, `connect`, `give`, `ask`, `savings`; `~/.config/jarvis/models.json` is yours ([MODELS.md](MODELS.md)) |
| How much of your Claude plan is used (the 5-hour and the weekly limit) | `jarvis-limits on`, or Show My Claude Limits on Jarvis Chat's Usage page. Off until you switch it on: it sets Claude Code's status line in `~/.claude/settings.json` (a copy is kept, and the status line you had keeps running). `jarvis-limits say`, `status`, `off` |
| Fewer notifications (quiet mode) | `jarvis-ctl set quiet on`. Only what needs you interrupts you: a question, a decision, a failure, or work you started yourself. An agent's or a scheduled job's "done" is not shown, spoken or put on the Needs you list; its report stays with the agent, and `jarvis-notify --recent` lists what was kept quiet. Messages from the same agent within 15 minutes become one notification and one Needs you item. Off until you switch it on. `JARVIS_NOTIFY_KEEP` and `JARVIS_NOTIFY_GROUP_MIN` in kit.env adjust it |
| The look | Jarvis menu › Settings › Display: Island Only (default), Island and Full-Screen Rings (while Jarvis is active), Rings Behind the Windows. Also `jarvis-theme island`, `overlay`, `on` |
| What runs when | `systemctl --user list-timers`; the agents are in `~/Library/LaunchAgents/com.jarvis.*.plist`, logs in `~/.local/state/jarvis/logs` |
| The Hammerspoon code | `~/.hammerspoon/jarvis/*.lua` (plain Lua: change it, or ask Jarvis to) |

**Focus mode and Do Not Disturb.** macOS gives programs no switch for Focus. `jarvis-focus` hides your distracting
apps and keeps Jarvis quiet by itself; to have it switch macOS's Focus too, make two Shortcuts in the Shortcuts app,
each with the single action "Set Focus": **Jarvis Focus On** (turn Do Not Disturb on) and **Jarvis Focus Off**.

mac.lua is checked when Jarvis loads: a misspelt name, an unknown modifier or a value of the wrong kind is listed under
Check Jarvis (and by `jarvis-mac errors` and `jarvis doctor`), and Jarvis keeps its own value. Modifiers are ctrl, alt
(Option), shift and cmd; a letter, digit or sign needs at least one (only f1 to f20 can stand alone); a key you write
replaces Jarvis's whole key (`mute = { key = "u" }` is ⌃⌥U). On a Mac an update brings the kit's changes to settings
files you never edited, and puts `<file>.kit-new` next to ones you did.

**Safety switches.** Pause Jarvis in the menu (`jarvis-ctl pause`) stops every Claude call Jarvis makes; Stop
Everything Now (`jarvis-ctl pause --stop`) also stops the jobs that are running. `⌃⌥.` stops it talking and keeps
Claude's hands off the Mac for a minute. `⌃⌥⇧P` turns the wake word and gestures
off, and later brings back only what was on. `jarvis-kit uninstall` removes the kit, takes its line out of
`~/.hammerspoon/init.lua` and its hooks out of `~/.claude/settings.json`, and restores what it replaced.

## What isn't on a Mac yet

- **Discord DM alerts and replies** (`jarvis-discord`, `jarvis-reply`): they drive the Discord window key by key on Omarchy.
- **The crash fixer** and the **task bar widget**: Omarchy-specific.
- **The wake word** ("Hey Jarvis") and **hand gestures** install but are experimental: they run in the background
  outside Hammerspoon, so macOS asks for the microphone / camera for the Python that runs them, and that prompt
  doesn't always appear for a background job. Each also needs its own download first (`jarvis-kit setup-wake`,
  `jarvis-kit setup-gestures`); the menu says so when you switch one on without it. Hold-to-talk needs neither.
- **Routines that watch Documents, Desktop or Downloads**: macOS protects those folders. The first time such a
  routine runs, macOS may ask whether Python (and then Claude) may look in the folder: click Allow. If macOS says no,
  Jarvis puts a note in *Needs you* telling you where to switch the folder on (System Settings › Privacy & Security ›
  Files and Folders). This has not been tried on a real Mac yet.
- **Your own `say`**: the kit's `say` (Jarvis's voice) comes before macOS's on Jarvis's PATH. `say -v Daniel "..."`,
  `say -o file.aiff` and the other options still go to macOS's own `say`.
- **Battery temperature** (always shows 0).
- Jarvis Chat's microphone button (use `⌃⌥V`, or the Mac's own dictation).

## When something is off

Start with Jarvis menu › Help › **Check Jarvis**. From Terminal:

```sh
jarvis doctor                 # Homebrew tools, Hammerspoon, the three permissions, the keys, the schedule, the hooks
jarvis setup                  # the set-up window again
jarvis-mac errors             # anything in Jarvis's Hammerspoon code that didn't load
jarvis-mac reload             # reload Hammerspoon's config
tail -50 ~/.local/state/voice-command/log.txt     # what the voice heard and did
```

- **A key does nothing.** Jarvis menu › Settings › Keyboard Shortcuts shows whether it was set, and why not.
- **Holding the talk keys gets no answer.** The island says why. "Jarvis couldn't record that": the microphone isn't
  allowed. "Jarvis can't turn speech into text yet": the speech model isn't downloaded. The set-up window has a
  button for each.
- **The keys work in Terminal but jobs fail with "claude: command not found".** The keys and background jobs don't
  start with your Terminal's PATH. Open Terminal, go to the kit (`cd ~/Work/jarvis-kit`) and run `./install-mac.sh`
  again: it remembers where your tools are.
- **Nothing shows over a full-screen app.** Hammerspoon's Dock icon is on (`jarvis doctor` says how to switch it off).
- **A menu bar icon next to the island does nothing when clicked.** While Jarvis listens, works or answers, the
  island covers that part of the menu bar for a few seconds: click again once it has shrunk. If it happens while the
  island is quiet, that is a fault: tell Jarvis, and meanwhile `jarvis-mac setting set hud.island off` takes the island
  away (its short lines come as notifications instead).
- **Terminal says "systemctl: command not found" or "jarvis-agents: command not found".** The PATH line isn't in a
  file your shell reads. `jarvis doctor` says which file (run it as `~/.local/bin/jarvis doctor`); running
  `./install.sh` again from `~/Work/jarvis-kit` adds the line to `~/.zprofile` and to bash's login file. Then open a new
  Terminal window.
- **The parity check fails with "needs PyYAML to read features.yml".** Run `brew install pyyaml` (`jarvis doctor`
  asks for it once the check is set up). With nothing set up (no `~/.config/jarvis/parity.json`) it needs nothing.

The Hammerspoon console (Hammerspoon's menu bar icon › Console) shows errors as they happen. Paste any of it into a Jarvis chat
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
- The mock (`tests/mac/mock_hs.lua`) is strict where real Hammerspoon bites: a script that leaves something running
  must not hold Hammerspoon's pipes, `performAction` and `setAttributeValue` answer instead of raising, a fade-out
  finishes later, `bringToFront` pins a window. Keep it that way when you add to it.
- `tests/mac/hs_api_check.py <hammerspoon source>` checks every `hs.*` name and table key the Lua uses against
  Hammerspoon's own documented API; `tests/mac.sh` runs it when `HAMMERSPOON_SRC` points at a checkout
  (`git clone --depth 1 https://github.com/Hammerspoon/hammerspoon`). `tests/mac/render_hud.py` draws what the Lua
  asks Hammerspoon to draw, which is where the pictures on this page come from (`tests/mac/make_pictures.sh`).
