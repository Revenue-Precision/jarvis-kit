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
- On a Mac a chat keeps answering while you open another one or start a new one: the list shows a spinner on the
  chats that are answering and a dot on the ones that finished while you were elsewhere. Right-click a chat that
  is answering for Stop Answering; Delete stops it first.
- Paste or drop an image or a file to attach it. A file you sent opens again from its chip in the chat, and a
  picture shows there as a thumbnail. The microphone button dictates with Superwhisper, and the speaker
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
| Agents | **Running now**: every agent at work with a bar and "~8–25 min left" (about 4 in 5 jobs like it finish within that), measured from past jobs of the same kind, and how often recent jobs did finish within the time shown (`jarvis-progress accuracy`). Your scheduled agents at a glance (Map, Cards), each with its panel: last and next run, a quick chat, its report and questions, **Talk to agent**, **Resume last run**, **Run now**; suggestions from a review of your agents; a Plain or HUD look. On a Mac (Plain look) each agent shows the marks of the services it works with, and **Templates** is a page of the kit's ready-made agents to switch on or make your own (a name, times, notes). **List**: every agent session with **Open** (its terminal), the main Jarvis terminal, background jobs with their reports | `jarvis-agents` (below); `~/.config/jarvis/agents.json`, `jarvis-agent open`, `jarvis-session`, `~/.local/share/jarvis/jobs/` |
| Night | The night list, add to it, the latest night report | `jtask json`, `jtask add … --for claude`, `~/.local/share/jarvis/night/` |
| Usage | Claude: asks, tokens, API-equivalent cost, Jarvis did, Used for, Tips (New tips), By feature; today / 7 days / all time. Antigravity: each model group's 5-hour and weekly limits (% used, reset countdown), every minute and on refresh; a quiet card when agy isn't installed or signed in. Also shown without the kit when agy is there | `jarvis-stats --json`, `jarvis-insights --json`, `agy usage --json` |
| Pictures | Local Nano Banana picture studio (hidden by default; switch on in Settings › General › **Show Pictures**): justified gallery, floating composer bar with model prices, aspect glyphs, sizes, 1–4 variations, reference chips and last-30 prompt history, full viewer with mask paint-to-edit, `editOf` version strip, undo/redo and before/after compare | `jarvis-image --serve`, `~/Pictures/Jarvis/`, `~/.config/jarvis/gemini.env` |
| Commands | Your slash commands and skills, and things to ask, as one-click prompts | `~/.claude/commands`, `~/.claude/skills`, the working folder's `.claude` |
| Controls | Voice replies, wake word, hand gestures, battery saver, theme mode, animation, task nudges | `jarvis-ctl set <key> on\|off`, `jarvis-ctl motion` |
| Connections | Whether Claude, Gmail, Google Calendar, Slack, GitHub, Vercel (CLI and connector), Supabase, the Hub and Discord alerts work, and every other connector your Claude account has, each with its own mark and a one-click fix; your own MCP servers, added and removed | `claude mcp list/add/remove`, `gh auth status/login --web`, `vercel whoami/login`, `systemctl --user` (Discord), claude.ai connectors page |
| Guide | How to use Jarvis (EN/PT): the views, things to ask (one click into the message box), agents and the terminal, connections, voice, privacy, shortcuts | the kit's START-HERE and FIRST-10-MINUTES |

Without the kit (a Mac, or Omarchy without it) the rail has only Chat, Commands, Connections and Guide.

On a Mac the window has one sidebar instead of the rail and the chat list: New Chat, Today, Work, Agents, Night and
Usage with their counts, then your chats by date (right-click one to delete it), and at the bottom what Jarvis is
doing and the Settings gear. Chats with an agent are not in that list: they are under the Agents row, behind the
chevron at its end, closed until you click it or open one of them (the row shows a spinner while one is answering). The toolbar sits level with the window buttons and holds each view's actions. Commands,
Controls, Connections and Guide live in Settings (⌘,) and the command palette (⌘K), which reaches every view, chat
and setting.

On a Mac, Settings also has **Models**: connect the other AI tools Jarvis can hand work to (ChatGPT through `codex`,
Gemini, a model on this computer through Ollama or LM Studio, and Grok or another service with an API key), say what
each takes, test it, and switch on "Let Jarvis choose the model for each task". It runs the kit's `jarvis-models`
(`src/models.h`); a key is passed to it on standard input and never kept by the app. `docs/MODELS.md` has the rest.

### The agents view

The Agents tab opens on your scheduled Jarvis agents. **Map** puts them in blocks around the Jarvis core (Your day,
Reports, System, Other: which agent goes where is yours to set in `~/.config/jarvis/agents-view.json`); a coloured
line from the core to a block shows what is waiting there: blue for an improvement (the cyan accent in HUD), violet
for a note one agent passes to another, amber for a question for you, and the text colour for your message while it
waits for its reply (the same four colours whatever your theme's accent). **Cards** shows the same agents in a grid.
Each card has a status dot (running, done, failed), when it ran and runs next (or that it's switched off), a line of
what it did, how many questions wait, an ask button (a quick question or instruction, answered in the panel) and a
talk button (a chat with a Claude session that knows the agent). **List** shows agent sessions and background jobs.

**New Agent…** opens the kit's ready-made agents (`jarvis-routine templates --json`, Jarvis for Mac), by category:
each with one line of what it does, when it runs and what it needs, and one **Switch On** button. Click a template
to read more and to change its time first; one that watches a folder asks for the folder. A template whose
connection is missing says so ("Needs Slack: connect it in Settings › Connections") with a button to Connections.
Switching on runs `jarvis-routine add --template <key> [--at …] [--watch …]`, which calls no model; the template
then shows as On, the page reads its agents again, and a line says what is on and when. What `jarvis-routine` says
when it refuses is shown on the template. **Describe Your Own…** puts "Make me a new scheduled agent that" in the
chat, which is also all New Agent… does where `jarvis-routine` isn't installed. On a Mac in the Plain look the
picker is a sheet with the Mac controls; in the HUD look and on Linux it is a pop-up in the tab's own look. Esc
closes it, the arrow keys move through the templates, Return switches the chosen one on.

**Agents open as chats.** Talk to Agent, Resume Last Run and an agent session's Open each open a conversation in the
chat list instead of a terminal: the app asks the kit what to open (`jarvis-agents talk|resume <id> --json`,
`jarvis-agent open <name> --json`) and resumes that Claude session in the agent's folder like any other chat. Asking
again for the same agent goes back to the chat it already has (a Talk chat for twelve hours, a session for as long
as it is that session). An agent session that is open in a terminal right now is brought forward there instead, so
two windows never write to one session. `JARVIS_AGENTS_OPEN=terminal` in `~/.config/jarvis/kit.env` puts every one
of them back in a terminal, and `jarvis-agents talk <id> --terminal` does it once.
"Waiting", in the header, on a block and on the core ("for you"), always counts questions for you: the one thing that
never goes ahead without you. **Suggestions · N** counts everything that wants something from you.

On a Mac (Plain look) the Map and the Cards arrange themselves so that every agent is in view without scrolling,
whenever the window can hold them. The Map always keeps its picture: the core, the groups around it, and a line from
the core to every group. While there is room it is as above: the groups on the sides `agents-view.json` gives them,
three lines an agent (its name, when it ran and runs next, what it did). When that would be taller than the window it
moves groups to the other side, as few as it takes; if two columns still can't hold them, the core takes the middle
column of three, with a group above it and one below. If that is still too tall the rows give up a line: two lines (no
line of what it did), then one (the name, and when it runs next); at one line, a wide window gets more columns before
the page scrolls. Each step is taken only when the roomier one can't fit; the status dot, the question badge and the
selection stay, and clicking an agent shows the rest in its panel. The arrow keys follow the columns as they are
drawn. A page too narrow for a group on each side of the core (under 720 wide: a window under about 1020 with the
sidebar open, 780 with it closed, or a wider one with an agent's panel open) puts the core on top of two columns: over
both, or over the second when only that fits. Under 480 (the smallest window with the sidebar open) the groups stack
without it. Cards fit with more columns, then shorter cards. All of it holds with an agent's panel open beside the
page. Only when even one line an agent can't fit (a small window, very many agents) does the page scroll.

When there is room left under the Map (and the page is wide enough for three cards), an overview sits there: **Needs
you** (the questions waiting, each opening in the suggestions pane), **Coming up** (what runs next, the soonest first)
and **Works with** (every service the agents use, by name and mark, with how many agents use it and whether it is
connected). It takes three rows of that room, or two; the Map is laid out as if it weren't there, and the page never
scrolls for it. While it shows, the strip of marks in the head makes way for it (`src/pages/MacAgentsOverview.qml`).

Click an agent for its panel: last ran and next run, **Ask or tell** (a quick chat: a short reply in seconds, small
changes made on the spot), the conversation or the last report (or, without one, the last lines the agent printed),
its questions with their answers as buttons, its schedule, and **Talk to agent** (a terminal with a new Claude session
that knows the agent's schedule, script, brief and last report), **Chat**, **Resume last run** (the exact Claude
session of its last run), **Suggest**, **Run now**, **Full report** and **Switch off**. An agent that is switched off
on this computer (moved from another one, say) has **Switch on** instead, with a reminder above it: if it also runs on
another computer, switch it off there first, since anything that sends must run on one machine. **Suggestions** in the header lists what a
review of your agents (read-only: it changes nothing) suggests: **Approve** starts a background Jarvis job that makes
the smallest change (the suggestion says **Working on it…** meanwhile, and if that fails, why, with **Try again** and
**Skip**), **Skip** keeps it from coming back for 30 days, and two switches let notes or improvements go ahead without
asking. Questions always wait for you. A question that starts a background job (one an agent proposed in a quick
chat) or asks a plain yes to a change shows all of what saying yes does, above its answers, before you answer: first
what you said in that chat (for a job a chat proposed, and only then) or why the change came up, then the job's whole
text or the exact change (it scrolls when long). **Get suggestions** runs a review now; it takes a few minutes, and the core
turns amber while it works, whoever started it (you, the optional weekday schedule, a terminal).

Two looks, for the whole tab (Map, Cards, List, the panel, the suggestions and the keys): **Plain**, the window's own
colours and font, light or dark (the default), and **HUD**, a dark panel with a cyan accent, bracketed blocks, the
core with its rings and a monospace font. The **Plain | HUD** switch in the tab's header (or H) changes it at once and
keeps it, through `jarvis-agents settings theme plain|hud`, in `~/.config/jarvis/agents-view.json` (the same path on a
Mac). Jarvis Chat reads the look from that file before it shows the tab, and again whenever the file changes, so a look
set by voice or in a terminal shows at once, with no flash of the other one; when the file names no look, it's Plain.

Keys, while the tab has the keyboard and you aren't typing: arrows pick an agent, Space or Enter opens it, U asks it
something, T talks to it in a terminal, L resumes its last run, O opens the full report, S gets suggestions (for the
open agent, or all), up and down pick a suggestion in an open panel or the suggestions (or click one), A approves
and X skips the picked one (nothing else: with none picked, the key picks the first, and with nothing open it opens
the suggestions; a question takes one of its own answers), M switches Map and Cards, H switches Plain and HUD, R
refreshes, Esc closes, ? shows the keys. The tab refreshes every 30 seconds while it's open (every 5 while a review
runs), and after everything you do; if a refresh fails, a line under the header says so.

Everything comes from `jarvis-agents`, with fixed argument lists: `list --json`, `suggestions --json`, `chat <id>
--json`, and `ask`, `talk`, `resume`, `open`, `run`, `enable`, `disable`, `review`, `apply`, `skip`, `answer` and `settings`
for the buttons. Without it (no kit, or a kit from before it) the tab is the List, with a line saying the agents view needs a
newer kit. Agents and models write the names, summaries, reports, replies and suggestions, so the tab shows them as
plain text, never formatting.

### Opening on a view

`jarvis-chat --view agents` opens the window on the Agents tab (also `today`, `work`, `night`, `usage`, `pictures`, `commands`,
`controls`, `connections`, `guide`, `foryou`, `timeline` or `chat`). When the window is already open, the second launch hands the view to
it (the window comes forward on that view) and exits, also while the first window is still starting; a second
launch without `--view` opens a second window, as before. The socket is in a folder only you can write to:
`$XDG_RUNTIME_DIR` on Linux, your own temporary folder on a Mac, else a folder of its own (mode 700) in the temporary
folder. On a Mac: `open -n -a "Jarvis Chat" --args --view agents`.

`jarvis-chat --agent-chat talk:<id>` (also `resume:<id>` for an agent's last run, and `session:<name>` for an agent
session) opens that agent as a chat, in the window that is open when there is one. It is what `jarvis-agents talk`
and `jarvis-agent open` run.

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
chat says so with a **Continue in the terminal** button. Agents open as chats (above); the same terminal button
carries an agent's chat on in a terminal.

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

The app runs only on the Qt inside it. `bin/build-mac` leaves out the copied Qt plugins whose own Qt library isn't in
the app (PDF pictures, the on-screen keyboard, 3D), and stops if anything in the app still points at a library
outside it. Before, on the Mac that built it, one of those plugins loaded Homebrew's Qt beside the app's own.

### When the window freezes (Mac)

If the window stops answering for a minute, Jarvis Chat closes itself and opens again on the chat you had open, and
says so. A reply that was being written stops with it: send "continue" and it carries on from where Claude was.
Each time, a report is left in `~/Library/Application Support/jarvis-chat/freezes/` (the last ten are kept) with
where every part of the app was at that moment, which is what a fix needs. A window that freezes three times in
fifteen minutes is left as it is, with its report.

`JARVIS_CHAT_WATCHDOG=off` (in `~/.config/jarvis/kit.env` or the environment) switches this off, and
`JARVIS_CHAT_WATCHDOG_SECONDS=120` changes the minute. On Linux it is off unless you set `JARVIS_CHAT_WATCHDOG=on`;
on Windows `on` writes the report but doesn't reopen the app.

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

**ChatGPT (via Codex)** and **Gemini (via Gemini CLI)** appear in the list when `codex` or `gemini` is installed
(the app looks for them on your login shell's PATH when it starts). A chat on one of them runs that tool in the chat's
folder, with your own plan:

```sh
codex exec --json --skip-git-repo-check --sandbox workspace-write [-c model_reasoning_effort="<effort>"] [resume <id>] -
gemini --output-format stream-json --approval-mode auto_edit [--resume <id>] [--include-directories=<folders>] --prompt=<message>
```

(codex reads the message on its standard input; its effort is low, medium or high, and xhigh and max ask for high.)
Each keeps its own thread beside Claude's, with the same note when the chat moves between them, and one whose thread
is gone starts fresh by itself. Their steps (commands, file edits, searches) show like Claude's. They don't have
Jarvis's connections (Gmail, Calendar and the rest): those stay with Claude. codex may change files only inside the
chat's folder; Gemini edits files but skips shell steps that would need your OK. Continue in Terminal resumes the one
that answered last. A tool that isn't signed in says how to sign in (run it once in Terminal).

Inside that sandbox codex has no network and can't talk to other programs, and what fails there doesn't look like a
refusal: a model on this computer "isn't running", the desktop "didn't answer". `JARVIS_CHAT_CODEX_ACCESS` in
`~/.config/jarvis/kit.env` (read at each message, no restart) widens it:

| Value | What ChatGPT can do |
|---|---|
| unset, or `folder` | Change files in the chat's folder. No network. The default. |
| `network` | The same sandbox, with the network: a model on this computer, local servers, the web. |
| `full` | No sandbox: it runs commands as you, anywhere, without asking. With Jarvis for Mac it is told to read `~/.config/jarvis/mac-rules.md` first, so it can look at and drive the Mac with `jarvis-mac`. |

`full` is the only one that can drive the computer, and nothing reviews what it runs: switch it on only if you would
hand that ChatGPT session your keyboard.

**Auto and a model on this computer** appear in the list when the kit's `jarvis-models` is installed (see
`docs/MODELS.md` in the kit). With **Auto**, each message is shown to `jarvis-models route --feature chat --tools some`,
which answers with the model for it (a quick one for a short question, the strong one for heavy work) and why; the
chat says so in a grey line whenever the pick changes. After its first reply a chat stays on the engine it began on
(`--engine`), so the thread is kept. A **local model** you switched on (`jarvis-models local on`) is in the list by
name: those messages run Claude Code pointed at the local server (the `ANTHROPIC_BASE_URL` and model names
`jarvis-models` gives), with a thread of their own, and never leave the computer. A chat can use tools, so Auto sends
a chat message to the local model only when you declared that model able to use them; picking it by hand always
uses it. If `jarvis-models` can't answer, the message goes to Claude's default and the chat says so.

**Several chats at once (Mac).** Each conversation that is answering has its own `claude` process; nothing is shared
between them but the list. Quitting the app stops them all.

**Long replies.** On a Mac, two or more tool steps in a row fold into one line ("12 steps"). The list is given only
the rows that are showing (`FoldedEntries` in `src/entrymodel.cpp`), so a reply with hundreds of steps opens, stops
and folds as fast as a short one.

Chats are kept in `~/.local/share/jarvis-chat/conversations/` (one JSON file each, written atomically), pasted
images in `~/.local/share/jarvis-chat/attachments/` (with a copy of any file attached from a temporary folder, such
as a screenshot dragged from its preview, so it can be opened again later), settings in `~/.config/jarvis-chat/settings.json`, and a
language picked in Settings in `~/.config/jarvis-chat/language` (on a Mac, `~/Library/Application Support/jarvis-chat/`
in place of `~/.local/share/jarvis-chat/`, and `~/Library/Preferences/jarvis-chat/` in place of
`~/.config/jarvis-chat/`). Opened from the Finder, a Mac app gets a bare
`PATH`, so on macOS the app asks the login shell for the person's `PATH` once at start, so Claude Code and the tools
it runs are found.

Whether Claude is signed in comes from `claude auth status --json`; **Sign in** runs `claude auth login`, which
opens the browser. **Install Claude Code** runs `curl -fsSL https://claude.ai/install.sh | bash`.

## Shortcuts

On Linux, Ctrl+1…9 switch views (⌘ is Ctrl's place on a Mac). The Mac look (on a Mac, or on Linux with
`JARVIS_CHAT_LOOK=mac` in kit.env) keeps Ctrl as ⌘ (⌘N, ⌘O, ⌘V, ⌘B, ⌘, and ⌘Q), and a few keys differ: ⌘K opens
the command palette, ⌘F finds a chat in the sidebar, ⌘1 to ⌘7 open Today, Work, Agents, Night, Usage, For You and
Timeline, ⌃⌘S (or ⌘B) shows or hides the sidebar, ⌘R refreshes a view, and ⌘, opens the Settings window.

| Key | Does |
|---|---|
| Enter | Send |
| Shift+Enter | New line |
| Esc | Back out one step: the palette, notifications, help, the inspector, settings, then back to the chat, then stop Jarvis |
| Ctrl+P | Command palette. Empty, it shows suggestions, recent activity, recent chats and the views; type to search everything (views, chats, the model and effort, switches, focus, agents, settings). The last row always asks Jarvis what you typed; Ctrl+Enter picks it straight away |
| Ctrl+J | Notifications |
| Ctrl+1…9, 0 (or 1…9, 0 when not typing) | Switch views, in rail order (the numbers are on the rail) |
| ↑ ↓, ← →, / | In the timeline: move, change the filter, search |
| P | On the timeline's Progress page: pin the selected project to the top, or unpin it |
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
Mac), the theme, the language, `say` and the login-shell `PATH`. `macos/` holds the app's Info.plist and icon; `icon/` holds the icon's drawing and what makes the icon files from it (`icon/README.md`). `src/streamparser.cpp` turns Claude's
stream-json into chat events and plain-words tool lines, `src/backend.cpp` runs Claude and keeps the chats (several can answer at once), `src/kit.cpp` runs the Jarvis kit's commands for the views, `src/models.cpp` is Settings › Models (jarvis-models), `src/activity.cpp` builds the timeline, notifications and the HUD's run
counts from the kit's files, `src/shots.cpp` is the screenshot helper, `src/theme.cpp` derives the palette
(design tokens: surfaces, borders, text levels, accent, status, radii, the type scale, and density: one
knob, `kDensity` or `JARVIS_CHAT_DENSITY=1.15`, that scales every gap, row and control height) and holds the Mac palette, and the QML files are the
window. Linux: `Card`, `ActionButton`, `Field`, `Select`, `Toggle`, `Segmented`, `Keycap`, `FocusRing`, `Shadow` and
`QuietScrollBar` are the shared controls; views use those and `theme.*` tokens rather than raw colours. The Mac look: `src/mac/` (controls), `src/pages/` (Today, Work, Agents, Usage...), `src/chat/` and `src/settings/` (the Settings window). `tests/fixtures/` holds recorded (scrubbed) Claude output.
