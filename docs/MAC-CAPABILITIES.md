# What Jarvis for Mac can do

Everything Jarvis for Mac can do today, in four parts: talking to it, controlling the Mac, running your agents and jobs,
and making it yours. Each line says how you use it and, where it matters, who may use it. Install steps are in
[MAC.md](MAC.md); what to say on day one is in [FIRST-10-MINUTES-MAC.md](FIRST-10-MINUTES-MAC.md).

**How sure this is.** Jarvis for Mac is in daily use on a real Mac, and its tests run without one: the installer, every script and the
Hammerspoon code run against a pretend Mac and a mock of Hammerspoon, every Hammerspoon name is checked against the
source of the version Homebrew installs (1.1.1), and Claude Code's permission-hook behaviour was measured on Claude Code
itself. What only a real Mac can show (what macOS draws and allows) is proved by one command on yours:
`jarvis-mac selftest`. It tries each capability harmlessly (in a new TextEdit document it closes without saving) and
says what works. Jarvis menu › This Mac › Check This Mac… runs it too.

## Talking to it

| What | How |
|---|---|
| Talk | Hold `⌃⌥V`, speak, let go. Or hold one key on its own (Right Option, Right Command, Right Control or fn: Jarvis menu › Settings › Hold a Key to Talk) |
| Type a request | `⌃⌥H`, or Jarvis menu › Type to Jarvis… |
| Look at this window | `⌃⌥L`: Jarvis reads the window in front and tells you the useful thing |
| What needs you | `⌃⌥N`: approvals, permission requests, agents' questions, finished and failed jobs, pull requests |
| Stop | `⌃⌥.`: stops it talking at once, and keeps Claude's hands off the Mac for a minute |
| Mute, privacy | `⌃⌥⇧M` mutes the voice (answers show in the island); `⌃⌥⇧P` switches the camera and mic listening off and back |
| See what it is doing | The island under the notch: listening, your words, the answer, what needs you, jobs running, the next meeting |
| Hear it | Jarvis's own voice (Kokoro, on the Mac) once downloaded, until then the Mac's voice; your choice of Mac voice |
| A proper chat | Jarvis Chat (the app), or `jarvis` in Terminal |
| "Hey Jarvis" | The wake word, experimental on a Mac |

## Controlling the Mac

Inside apps Jarvis works through macOS Accessibility, so your pointer and keyboard stay yours; a small ring shows where
it acts. `jarvis-mac help` lists every command; you can just ask in plain words.

| Area | What it can do | Ask, or run |
|---|---|---|
| Windows | List, bring forward, move, resize, tile (halves, thirds, quarters, maximise, centre), full screen, minimise, close, move to the other display | "put this on the left", `jarvis-mac tile left`, `focus`, `move`, `resize`, `close`, `screen next` |
| Desktops | List desktops (Spaces), go to one, move a window to one | "go to desktop 2", `jarvis-mac space 2`, `to-space 2 Slack` |
| Apps | Open, quit, hide, show, which are running; force quit (a model needs your OK first) | "open Safari", "quit Notes", `jarvis-mac quit <exact name>` |
| Inside an app | List its buttons and fields (numbered), press, fill in, read the window, menus by path, tick and untick boxes, choose in pop-ups, select tabs and rows, focus a field, read or replace the selected text, any other Accessibility action | "press Send in Mail", `jarvis-mac ui`, `press`, `set`, `read`, `menu "File > Export as PDF…"`, `check`, `choose`, `select`, `selection`, `act` |
| Waiting | Wait until a button, a window or some text appears or goes | `jarvis-mac wait window title:Export`, `exists` |
| Keyboard | Type text or press keys in the app you name (refused unless it is in front), or send them to an app in the background | `jarvis-mac type "…" --to Slack`, `key "cmd+s" --to Notes [--background]` |
| Pointer | Click, double-click, right-click, drag, scroll, hover; by screen point or by a point in a window's picture | `jarvis-mac click --in Safari X Y`, `drag`, `scroll`, `hover` |
| Screen | A picture of a window or the screen (with its frame and scale); "look at this" for what's on screen | `jarvis-mac screenshot file.png window Safari` |
| Browser | This page's address, title and text; the tabs; open a site in a new tab; switch or close a tab (Safari, Chrome, Arc, Brave, Edge, Vivaldi) | "what's this page?", `jarvis-mac browser url \| tabs \| text \| open <url>` |
| Sound and screen | Volume, mute, output and input device, input volume, microphone mute, brightness, dark mode | "volume 30", "switch to AirPods", "dark mode", `jarvis-mac audio out AirPods` |
| The Mac | Lock, sleep, keep awake, Wi-Fi, battery, how long you've been idle, Do Not Disturb (with two Shortcuts you make once) | "lock", "keep the Mac awake", `jarvis-mac wifi off` |
| Media | Play, pause (by the real state: "pause" never starts paused music), next, previous; Spotify and YouTube by name | "pause the music", "play something chill" |
| Clipboard | Text and pictures | `jarvis-mac clipboard`, `clipboard image file.png` |
| Anything scriptable | AppleScript for scriptable apps, your Shortcuts, opening files and URLs | `osascript`, `shortcuts run "…"`, `open` |
| Files | Find by name, open | "open the Acme proposal" |

### Who may do what

- **You** may do everything.
- **A model** (the voice's quick brain, a background job, an agent, any Claude Code session) is told apart by its parent
  processes. It can't run Lua inside Hammerspoon (`jarvis-mac hs`), run JavaScript in a page, or turn off the
  stand-down. It can't type, press keys or paste into a terminal, and it needs your OK in Needs You to force-quit.
  Claude Code's own permission rules are the hard limit for the voice and for jobs; this is the second line.
- **Visible and logged:** every change a model makes shows a line in the island and is written to
  `~/.local/state/jarvis/logs/mac-actions.log` (Jarvis menu › This Mac › What Jarvis Did on the Mac).
- **One at a time:** one model drives windows and keys at a time (another gets "try again in a moment"), and none types
  or clicks while you are typing or moving the pointer.
- **Hands off:** the stop key, or Jarvis menu › This Mac › Hands Off the Mac for a Minute, keeps every model off the Mac.
- **The right app:** anything that changes something names the app exactly ("quit Code" never quits Xcode), and a number
  from a listing is only pressed in the window it came from.

## Running your agents and jobs

| What | How |
|---|---|
| Hand Jarvis a job | "go and research standing desks", or Jarvis menu › Jobs › New Job…: a background Claude does it, reports back by voice and puts the report in Needs You |
| Follow, stop, retry a job | Jarvis menu › Jobs › a job › Show Progress, Stop This Job, Try Again (`jarvis-jobs log`, `stop`, `retry`); "stop the desk job" |
| Approvals | A job asks before anything that sends, buys or deletes (`jarvis-approve`): Approve or Reject in Needs You; it waits up to four hours |
| Answer Claude Code's permission requests | Needs You shows exactly what a session wants to run: Allow Once, Deny, Open Session. Answer there or in the terminal; the first answer wins. "Allow it" by voice when only one is waiting |
| Product agents | One long-lived Claude per product repo: Jarvis menu › Agents › an agent › Open Session or Give It a Task… ("have the site agent fix the footer"): it works on a branch and opens a pull request, never merges |
| Your scheduled agents | Jarvis Chat's Agents tab (Jarvis menu › Agents › Show All Agents…, `jarvis agents`, "show me my agents"): Map, Cards or List, Plain or HUD look (Plain to start; HUD stays once you pick it). An agent launchd runs from its LaunchAgent shows as on even when Jarvis's own list lacks it (`jarvis doctor` says how to hand it over); `jarvis-agents log <id>` shows what it printed. "How are my agents doing?", "run the leads agent now"; the Agents menu says when questions wait. Switch On / Switch Off in an agent's panel (`jarvis-agents enable|disable <id>`) moves an agent between computers: agents brought from Omarchy arrive switched off, with a reminder to switch them off there first. Get Suggestions ("review my agents", `jarvis-agents review`): a read-only review that suggests small improvements, which you approve or skip (an approved change runs no code and edits only that agent's brief, or its own script for an improvement you approve); questions go ahead only on Yes, Go Ahead; optional on weekdays at 12:15 (`jarvis-agents-review.timer`) |
| Every Claude Code session on the Mac | Jarvis menu › Sessions: what each is doing (working, needs you, finished), including background sessions (`claude --bg`); open one, or send it a message |
| Recurring work | "every Monday at 9, chase late invoices", "when a file lands in Contracts, summarise it": routines, under Jarvis menu › Routines (run now, pause, delete) |
| On its own | Morning brief, meeting heads-ups with a Join button, the day wrap, the night shift (work you put on the night list) |
| Limits you set | Pause Jarvis (no Claude calls), Stop Everything Now (also stops running jobs), weekends off for agents; a job refused while paused shows as skipped and can be tried again |
| What every session knows | `~/.config/jarvis/mac-rules.md`: what it may do on the Mac and that it asks first |

## Making it yours

| What | How |
|---|---|
| Settings without an editor | Jarvis menu › Settings, or ask ("turn the island details off", "make the talk key F5"), or `jarvis-mac setting list \| set \| reset`: keys, hold-to-talk key, window snapping, the island and its details, the click ring, the timeline, Needs You as a page, the Mac voice, focus length and music, the battery saver |
| Your own settings file | `~/.config/jarvis/mac.lua`: it wins over everything else and is checked when Jarvis loads (mistakes are named, not obeyed) |
| Your own keys | `commands = { … }` in mac.lua: a key that runs any command |
| Your own code | `~/.config/jarvis/mac.d/*.lua`: your own Hammerspoon code next to Jarvis's, which can add `jarvis-mac` commands |
| Your own voice commands | `~/.config/voice-command/shortcuts.md` (phrase → command) and `fast.d/*.tsv` (instant, no Claude call) |
| Rules for Jarvis | "always answer in one sentence": `jarvis-mac persona add …` (and `persona undo`); or edit `persona.md` |
| The look | Island only, island and full-screen rings, or rings behind the windows (Jarvis menu › Settings › Display) |
| Your agents, routines, focus list | `agents.json`, routines in a sentence, `focus-distractions` (app names); your scheduled agents' blocks and look in `agents-view.json` |
| Updates keep your edits | Your edited files are never overwritten (the kit's new version goes next to them as `.kit-new`); kit.env keeps your comments |
| Coming from Omarchy | `./install-mac.sh --import <export>` brings your own Jarvis across, for you only (see MAC.md) |

## What macOS has to allow

| Permission | For | Where |
|---|---|---|
| Accessibility | Windows, buttons, fields, typing | Jarvis menu › Set Up Jarvis… (Privacy & Security › Accessibility › Hammerspoon) |
| Microphone | Hearing you while you hold the talk keys | the same window (› Microphone) |
| Screen Recording | "Look at this" and screenshots | the same window (› Screen Recording, called Screen & System Audio Recording on newer macOS) |
| Automation | Scripting an app the first time (Spotify, Terminal, a browser) | macOS asks once per app |
| Notifications (optional) | Buttons on notifications | System Settings › Notifications › Hammerspoon › Alerts (Persistent on macOS 15) |

## Not on a Mac yet, and the limits

- Discord DM alerts and replies, the crash fixer and the task bar widget (Omarchy only). The wake word and hand gestures
  are experimental. Jarvis Chat's microphone button (use `⌃⌥V` or the Mac's own dictation).
- The menu-bar extras on the right of the menu bar can't be worked by Jarvis yet; save and open panels are worked by
  typing a path.
- There is no second pointer: apps that draw their own controls (some games, some Electron apps) are worked with the
  real pointer for a moment, or by looking at a screenshot.
- Telling a model from you is a second line of defence: Claude Code's permission rules are what really limit the voice
  and jobs. AppleScript, which the voice may use, can do a great deal; it stays under those rules.
- Desktops (Spaces) depend on what each macOS version allows; Jarvis passes on macOS's own error when it refuses.
- Nothing here has run on a real Mac yet: `jarvis-mac selftest` and the first-run checklist in MAC.md are that test.
