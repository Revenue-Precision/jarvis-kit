# Jarvis Chat

![Jarvis Chat answering "What's on my calendar today?"](docs/screenshot.png)

A plain chat window over Jarvis, for people who would rather not use a terminal. Jarvis is Claude Code (the
`claude` command) set up the way the Jarvis kit sets it up: it can read your calendar and email, check on your
agents, and work with the files in your working folder. It runs on Omarchy (Linux) and on macOS; on a Mac without
the kit it is Claude with your files and the web.

- Type a message and press Enter. Replies appear as they're written, formatted, with a copy button on code.
- What Jarvis is doing shows as small grey lines ("Reading notes.md", "Searching the web…"). Click one to see the
  details.
- Past chats are in the list on the left. Each one keeps its Claude Code session, so Jarvis remembers it.
- Paste or drop an image or a file to attach it. The microphone button dictates with Superwhisper, and the speaker
  button reads replies aloud with the Jarvis kit's `say` (on a Mac: the Mac's own dictation and voice).
- It follows the Omarchy theme and language (English and Portuguese so far); elsewhere, the system's light or dark
  mode and language. Settings, or the links on the first screen, switch the language. From the theme it takes the
  accent, the status hues and light or dark, and draws with a calmer palette derived from them (near-neutral
  surfaces, hairline borders, a toned-down accent), set in Inter, which is bundled (SIL Open Font License).
- The first screen walks through what's missing: it installs Claude Code (Anthropic's installer from claude.ai) and
  signs in to Claude (`claude auth login`, in the browser) with a button each, then suggests things to ask. Errors
  people hit on day one (not signed in, no internet) are said plainly, with the fix next to them.

## The HUD, the timeline and notifications

A strip across the top of every view shows what's going on at a glance. Each chip opens the view behind it, and
chips without anything to show hide themselves:

- **Claude**: signed in or not.
- **Runs**: agent runs going now, with a pulse while they run.
- **Today**: runs done and failed today.
- **PRs**: pull requests waiting for review.
- **Spend**: today's API-equivalent spend.
- **Links**: connections that work, out of the total.
- **Focus**: the focus timer, while it runs.

On the right are the command palette (Ctrl+P) and the notification bell (Ctrl+J) with its unread count.

**Timeline** (second in the rail) is one feed of everything that happened, newest first and grouped by day:
- agent runs and background jobs (`~/.local/share/jarvis/jobs/*/job.json`, each with its report);
- everything `jarvis-tell` announced (`~/.local/state/jarvis/told.tsv`): PRs merged, reviews, conflicts,
  re-checks, roll-ups, disk and other alerts;
- morning briefs, day wraps and night reports;
- this app's chats.

Filter it (All, Runs, PRs, Alerts, Briefs, Chats) or search it. Enter or a click opens an entry: a run's report or a
brief in the **inspector**, a PR in the browser, a chat in the chat view. Moving through the list with the arrow keys
updates an open inspector as you go.

**The inspector** is a panel on the right, beside whatever view you're in (it replaces the old modal reader). It
shows a run's report, a brief or a night report, with the status, time and actions: *Ask Jarvis about this* (a new
chat with the report attached), *Open in browser*, *Open file* and *Copy*. Esc closes it.

For agent runs it also has:
- **Restart run** (failed or stopped runs): starts it again the way it first ran. An agent's run goes back to
  `jarvis-agent run <agent> <task>`; anything else to `jarvis-do [--cwd <folder>] --source retry <task>`. Both are
  existing kit commands, run with fixed argument lists, once per run per session.
- **Open PR**: when the report or the spoken line links a GitHub pull request.
- **Mark reviewed**: takes it out of the start screen's recap and shows a check in the timeline. Remembered in
  `~/.config/jarvis-chat/notifications.json`.

The filled button is the likeliest next step: Restart for a failed run, else Open PR, else Ask Jarvis. With the
inspector open, the palette lists the same actions first.

**The start screen** greets a returning user by time of day and shows *Since you were last here*: runs going now,
done, failed, merged and needing a look since the last visit. It has one row per project ("The Hub · 1 failed · 2
done") with that project's most important entry under it, failures first. A single entry opens in the inspector; a
project with several opens the timeline searched for it; *Got it* starts the count over. The last visit is noted every minute while the window is
in use, in `~/.config/jarvis-chat/notifications.json`. Below it are the three most recent chats and suggestions.

**In the chat**, hovering over a message shows Copy (and Edit for your own messages, which puts the text back in the
message box). The newest reply also has **Ask again**, and an error has **Try again**: both send the last message
again, with its files. Code blocks have their own Copy. While Jarvis works, a line under the conversation counts the
seconds and reminds you that Esc stops it.

**For you** (third in the rail, when the kit's `jarvis-human` is installed) lists the steps only you can do:
- items your agents left for you in their reports, under headings such as "For <your name>", "For you",
  "Decisions" or "DB steps";
- your open Hub tasks;
- your own steps, kept in the same list as `jtask`.

The rail badge and the start screen's *Since you were last here* card show how many are open. Tick one off (Space
on a focused row), snooze it (S: until tomorrow; right-click the clock for next week), or open where it came from:
the run's report in the inspector, its pull request, or the Hub task's details. Add your own at the top, or type
anything in the palette and pick *Add to For you*. Done stays done: each report step has a stable id, so a later
scan never brings it back. Ticking off a Hub task moves it to Done on the Hub. The list is read on start and every
two minutes; the refresh button reads the Hub again. See `jarvis-human --help` in the kit.

**Today's question** sits at the top of For you when the kit's daily get-to-know-you question (`jarvis-personal`,
with `interview` in `JARVIS_PERSONAL`) is waiting, so it can be answered by typing even with voice muted. Type an
answer and press Enter, or press *Skip* (this one) or *Not now* (no more today). A dot on For you in the rail, and
an *Answer today's question* entry in the palette, show one is waiting. Answers go through
`jarvis-personal answer`, into the profile and the interview log. Before the evening's question, *Ask now* (or
*Ask today's question now* in the palette) runs `jarvis-personal interview` early. `jarvis-personal` reads answers
that start with "skip", "next", "later", "stop" and the like as a skip or a stop, so the card warns before sending
one of those. The state is read from `~/.local/state/jarvis/personal/interview.json` every 30 seconds.

**The agent loop** shows as a card under it when the kit's `jarvis-loop` lane on this machine is on or has cards:
on, paused (and why) or off, today's builds and reviews against the budget, builds running and cards on hold. Each
card it's working on shows its stage in plain words (*needs an answer*, *gave up after 2 tries*, *too big: split it*),
who it's waiting on, since when (hover), and buttons for its preview and pull request. The history button shows what
the loop did lately, newest first ("14:20 T26-511 build finished with a pull request"). The card turns amber when
the lane is on but hasn't run for half an hour (a stopped timer, launchd job or machine) or the Hub didn't answer on
the last pass. It reads the loop's last pass (`jarvis-loop status --json --cached`, no Hub call) with For you,
every two minutes.

Cards that need you are in the list under *From your agents*, from `jarvis-human`. **Unblock** shows why the loop
stopped and the agent's questions, with a field for your answer: *Answer and unblock* puts it on the card for the
next build (Enter works too). **Review and merge** shows the reviewer's verdict, what was flagged for a person and
whether the preview is up, with buttons for the preview and the pull request; ticking it only marks it here, since
merging is what moves the card.

**Every view has the same header**: the view's icon and title on the left, its actions on the right (search,
refresh, the chat's folder), and a hairline only once content scrolls under it.

**Narrow windows** (under 960 px, such as a tiled half screen) get a compact layout:
- the chat list folds away (Ctrl+B or the header's chat icon brings it back);
- the HUD keeps only the chips that need you, and the palette button becomes a key;
- the inspector floats over the content instead of squeezing it.

**Notifications** come from the same files, read every 5 seconds:
- a finished run is announced as *Run complete*, a failed one as *Run failed*;
- merges, reviews, conflicts and alerts get their own banners;
- banners slide in at the top right and stack, wait while the pointer is over them, and open what they're about
  when clicked.

The bell's list starts with the last two days, and closing it marks everything read; that's remembered in
`~/.config/jarvis-chat/notifications.json`. The app doesn't read mako's history, because everything Jarvis sends to
mako is already in `told.tsv` and the rest is other apps' noise.

## Jarvis views

The rail on the left has the chat and, when the Jarvis kit is installed, the views from the Omarchy bar panel. They
read the same files and run the same kit commands the panel does (fixed argument lists, no shell), so the window and
the panel always agree. The places you work in (Chat, Timeline, Today, Work, Agents, Night) sit at the top; the
utilities (Usage, Commands, Controls, Connect, Guide) are pinned to the bottom. Numbering runs through both:

| View | Shows / does | From |
|---|---|---|
| Today | Status (listening, focus, speaking, jobs running), Focus 25/60 min, End focus, Where was I?, Look at the screen, the morning brief or day wrap (read aloud) | `jarvis-ctl status`, `jarvis-focus`, `jarvis-whereami`, `jarvis-look`, the briefs folder, `jarvis-brief say` |
| Work | PRs to review (click opens them), backlog items with **Start** | `jarvis-backlog prs --json`, `list --json [--sync]`, `start <id>` |
| Agents | Every agent session with **Open** (its terminal), the main Jarvis terminal, background jobs with their reports | `~/.config/jarvis/agents.json`, `jarvis-agent open`, `jarvis-session`, `~/.local/share/jarvis/jobs/` |
| Night | The night list, add to it, the latest night report | `jtask json`, `jtask add … --for claude`, `~/.local/share/jarvis/night/` |
| Usage | Claude: asks, tokens, API-equivalent cost, Jarvis did, Used for, Tips (New tips), By feature; today / 7 days / all time. Antigravity: each model group's 5-hour and weekly limits (% used, reset countdown), every minute and on refresh; a quiet card when agy isn't installed or signed in. Also shown without the kit when agy is there | `jarvis-stats --json`, `jarvis-insights --json`, `agy usage --json` |
| Commands | Your slash commands and skills, and things to ask, as one-click prompts | `~/.claude/commands`, `~/.claude/skills`, the working folder's `.claude` |
| Controls | Voice replies, wake word, hand gestures, battery saver, theme mode, animation, task nudges | `jarvis-ctl set <key> on\|off`, `jarvis-ctl motion` |
| Connections | Whether Claude, Gmail, Google Calendar, GitHub, Vercel (CLI and connector), Supabase, the Hub and Discord alerts work, with a one-click fix each; your own MCP servers, added and removed | `claude mcp list/add/remove`, `gh auth status/login --web`, `vercel whoami/login`, `systemctl --user` (Discord), claude.ai connectors page |
| Guide | How to use Jarvis (EN/PT): the views, things to ask (one click into the message box), agents and the terminal, connections, voice, privacy, shortcuts | the kit's START-HERE and FIRST-10-MINUTES |

Without the kit (a Mac, or Omarchy without it) the rail has only Chat, Commands, Connections and Guide.

Connections signs in with each tool's own browser flow: GitHub shows its one-time code in the window and opens
github.com/login/device; Vercel's sign-in opens on its own; Gmail, Calendar, Vercel and Supabase connectors open
claude.ai's Connectors page. Checks run in the background and again when you come back to the window. The Hub asks for
its MCP address, a token and your work email: the token goes to `~/.config/jarvis/secrets.env` (mode 600, as
`JARVIS_HUB_TOKEN`) and to Claude Code (`claude mcp add --scope user --transport http hub …`), and is never shown again.
Your own servers take a URL (http) or a command (stdio, split into arguments, no shell), for every chat (user scope) or
only the chat's folder (local scope).

Some things only a terminal does: Claude Code asking before a step, its built-in commands (`/model`, `/compact`),
and long sessions you keep an eye on. The terminal button in the chat's header resumes the chat's Claude session in
a terminal (`xdg-terminal-exec`; Terminal on a Mac), and when Claude was refused a step it needed your OK for, the
chat says so with a **Continue in the terminal** button. Agent sessions open in their own terminals from Agents.

## Install on Omarchy

```sh
bin/install     # builds and installs the package (makepkg asks for sudo)
```

Then open **Jarvis Chat** from the app launcher (`Super + Space`). The first screen installs Claude Code and signs in
if that hasn't been done yet.

## Install on a Mac

You need a Claude account with Claude Code (Pro, Max or Team) and macOS 13 or later on an Apple Silicon Mac
(M1 or newer).

1. **Get the .dmg.** Someone with access to this repo opens GitHub > Actions > **Mac build** > **Run workflow**, waits
   for it to finish, and downloads **Jarvis-Chat-mac** from the run's Artifacts (a .zip with the .dmg inside).
   Or build it yourself, see below.
2. **Open the .dmg** and drag **Jarvis Chat** onto **Applications**.
3. **Open it the first time.** The app isn't signed with an Apple developer account, so macOS says it can't check
   it. Click **Done**, open **System Settings > Privacy & Security**, scroll down to "Jarvis Chat was blocked" and
   click **Open Anyway** (once). After that it opens like any other app.
4. **In the app:** click **Install Claude Code**, then **Sign in** (your browser opens; sign in to Claude and come
   back). Pick a working folder in Settings if you want Jarvis to work somewhere other than your home folder.

Dictation: in the message box, press the Fn (globe) key twice; the Mac types what you say. Reading aloud uses the
Mac's voice (in Portuguese it uses the "Joana" voice when it's installed: System Settings > Accessibility > Spoken
Content > System Voice > Manage Voices).

On a Mac, chats are kept in `~/Library/Application Support/jarvis-chat/` and settings in
`~/Library/Preferences/jarvis-chat/`, and the shortcuts below use ⌘ instead of Ctrl.

### Build the Mac app yourself

```sh
brew install qt        # once (Homebrew: https://brew.sh)
bin/test               # optional: the tests
bin/build-mac          # build/mac/Jarvis Chat.app and build/mac/Jarvis-Chat-<version>.dmg
```

`bin/build-mac` builds with qmake, bundles Qt into the app with `macdeployqt`, signs it ad hoc and makes the .dmg.
An app you built on your own Mac opens without the "Open Anyway" step. The GitHub workflow
(`.github/workflows/mac-build.yml`) runs the same script and only runs when started by hand.

## How it talks to Claude

Each message runs

```sh
env -u CLAUDE_CONFIG_DIR OMARCHY_AGENT_CLAUDE_HOME= \
  claude -p --output-format stream-json --verbose --include-partial-messages \
         --permission-mode auto [--model <id>] [--effort <level>] [--resume <session id>]
```

in the chat's working folder (default `~/Work`, changed in Settings), the same way `jarvis-session` starts the Jarvis
terminal. The message goes in on stdin. The first reply's `init` event gives the session id, which is saved with the
chat and resumed for every later message. If Claude no longer has that session, the app says so and starts a fresh
one.

**Model and effort.** The pill next to the microphone picks the model (Opus 5.5, Sonnet 5.5, Haiku 5.5, Fable 5.2,
or Default, which passes no `--model` and leaves Claude Code's own setting) and the effort (Default, low, medium,
high, xhigh, max). Each chat keeps its own pick; a new chat starts with the last one. Changing the model mid-chat
keeps the same Claude session.

**Gemini models** appear under an **Antigravity** group when the Antigravity CLI (`agy`) is installed. The list comes
from `agy models`, grouped by family (Gemini 4 Neon, Carbon, Hydrogen, and the Orchestrators), cached in
`~/.cache/jarvis-chat/agy-models.tsv` and refreshed in the background at start and every 6 hours. Until agy answers
(or if it fails or takes over 15 s) the cache is used, or a built-in copy of the list. Those messages run

```sh
agy --model <family>-<level> --output-format stream-json [--conversation <id>] --print=<message>
```

The effort chips map to the levels each family has: Default is high, max is the family's top level, and a level a
family lacks runs at the nearest one (Carbon has no xhigh, so it runs at high; the chip is dimmed and says so). The
Orchestrators have no levels, so their id is passed as is. agy keeps its own conversation, saved beside Claude's
session, so switching between Claude and Gemini in one chat shows a note that the other model hasn't seen those
messages. The terminal button resumes whichever one answered last.

Chats are kept in `~/.local/share/jarvis-chat/conversations/` (one JSON file each, written atomically), pasted
images in `~/.local/share/jarvis-chat/attachments/`, settings in `~/.config/jarvis-chat/settings.json`, and a
language picked in Settings in `~/.config/jarvis-chat/language`. Opened from the Finder, a Mac app gets a bare
`PATH`, so on macOS the app asks the login shell for the person's `PATH` once at start, so Claude Code and the tools
it runs are found.

Whether Claude is signed in comes from `claude auth status --json`; **Sign in** runs `claude auth login`, which
opens the browser. **Install Claude Code** runs `curl -fsSL https://claude.ai/install.sh | bash`.

## Shortcuts

On a Mac, Ctrl is ⌘ (⌘N, ⌘K, ⌘O, ⌘V, ⌘B, ⌘P, ⌘J, ⌘1…9, ⌘, and ⌘Q).

| Key | Does |
|---|---|
| Enter | Send |
| Shift+Enter | New line |
| Esc | Back out one step: the palette, notifications, help, the inspector, settings, then back to the chat, then stop Jarvis |
| Ctrl+P | Command palette. Empty, it shows suggestions, recent activity, recent chats and the views; type to search everything (views, chats, the model and effort, switches, focus, agents, settings). The last row always asks Jarvis what you typed; Ctrl+Enter picks it straight away |
| Ctrl+J | Notifications |
| Ctrl+1…9, 0 (or 1…9, 0 when not typing) | Switch views, in rail order (the numbers are on the rail) |
| ↑ ↓, ← →, / | In the timeline: move, change the filter, search |
| Tab, Enter, Space | Move between buttons and press them |
| Ctrl+N | New chat |
| Ctrl+K | Search chats |
| Ctrl+O | Attach files |
| Ctrl+V | Paste text, an image, or files |
| Ctrl+D | Dictate with Superwhisper (Linux) |
| Ctrl+B | Show or hide the chat list |
| Ctrl+, | Settings |
| ? (when not typing), F1, Ctrl+/ | Show the shortcuts |
| Ctrl+Q | Quit |

Plain Q doesn't quit, since it would quit while you type.

## Develop

```sh
bin/build       # build/jarvis-chat
bin/test        # the stream-json parser, chat storage, session ids, the kit views, timeline and notifications,
                # theme and language, offscreen

# Screenshots of every view and overlay, rendered offscreen (nothing appears on screen):
JARVIS_CHAT_SHOTS=/tmp/shots QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software build/jarvis-chat
# ...in another Omarchy theme (a folder with theme/colors.toml), e.g. a light one:
JARVIS_CHAT_THEME_DIR=/tmp/latte JARVIS_CHAT_SHOTS=/tmp/shots-light QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software build/jarvis-chat
```

C++ and Qt Quick, built with qmake6, in the style of Omarchy's own apps. Platform code sits behind `Q_OS_MACOS`:
the file dialogs (the xdg-desktop-portal over D-Bus on Linux, `src/dialogfilepicker.cpp` with the native panel on a
Mac), the theme, the language, `say` and the login-shell `PATH`. `macos/` holds the app's Info.plist and icon. `src/streamparser.cpp` turns Claude's
stream-json into chat events and plain-words tool lines, `src/backend.cpp` runs Claude and keeps the chat, `src/kit.cpp` runs the Jarvis kit's commands for the views, `src/activity.cpp` builds the timeline, notifications and the HUD's run
counts from the kit's files, `src/shots.cpp` is the screenshot helper, `src/theme.cpp` derives the palette
(design tokens: surfaces, borders, text levels, accent, status, radii, the type scale, and density: one
knob, `kDensity` or `JARVIS_CHAT_DENSITY=1.15`, that scales every gap, row and control height), and the QML files are the
window. `Card`, `ActionButton`, `Field`, `Select`, `Toggle`, `Segmented`, `Keycap`, `FocusRing`, `Shadow` and
`QuietScrollBar` are the shared controls; views use those and `theme.*` tokens rather than raw colours. `tests/fixtures/` holds recorded (scrubbed) Claude output.
