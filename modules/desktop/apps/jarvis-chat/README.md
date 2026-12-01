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
  mode and language. Settings, or the links on the first screen, switch the language.
- The first screen walks through what's missing: it installs Claude Code (Anthropic's installer from claude.ai) and
  signs in to Claude (`claude auth login`, in the browser) with a button each, then suggests things to ask. Errors
  people hit on day one (not signed in, no internet) are said plainly, with the fix next to them.

## Jarvis views

The rail on the left has the chat and, when the Jarvis kit is installed, the views from the Omarchy bar panel. They
read the same files and run the same kit commands the panel does (fixed argument lists, no shell), so the window and
the panel always agree:

| View | Shows / does | From |
|---|---|---|
| Today | Status (listening, focus, speaking, jobs running), Focus 25/60 min, End focus, Where was I?, Look at the screen, the morning brief or day wrap (read aloud) | `jarvis-ctl status`, `jarvis-focus`, `jarvis-whereami`, `jarvis-look`, the briefs folder, `jarvis-brief say` |
| Work | PRs to review (click opens them), backlog items with **Start** | `jarvis-backlog prs --json`, `list --json [--sync]`, `start <id>` |
| Agents | Every agent session with **Open** (its terminal), the main Jarvis terminal, background jobs with their reports | `~/.config/jarvis/agents.json`, `jarvis-agent open`, `jarvis-session`, `~/.local/share/jarvis/jobs/` |
| Night | The night list, add to it, the latest night report | `jtask json`, `jtask add … --for claude`, `~/.local/share/jarvis/night/` |
| Usage | Asks, tokens, API-equivalent cost, Jarvis did, Used for, Tips (New tips), By feature; today / 7 days / all time | `jarvis-stats --json`, `jarvis-insights --json` |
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

**Gemini 4 Neon** appears in the list only when the Antigravity CLI (`agy`) is installed. Those messages run

```sh
agy --model gemini-4-neon-<effort> --output-format stream-json [--conversation <id>] --print=<message>
```

(effort high when left on Default, max maps to xhigh). agy keeps its own conversation, saved beside Claude's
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

On a Mac, Ctrl is ⌘ (⌘N, ⌘K, ⌘O, ⌘V, ⌘B, ⌘, and ⌘Q).

| Key | Does |
|---|---|
| Enter | Send |
| Shift+Enter | New line |
| Esc | Stop Jarvis, or close what's open |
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
bin/test        # the stream-json parser, chat storage, session ids, the kit views, theme and language, offscreen
```

C++ and Qt Quick, built with qmake6, in the style of Omarchy's own apps. Platform code sits behind `Q_OS_MACOS`:
the file dialogs (the xdg-desktop-portal over D-Bus on Linux, `src/dialogfilepicker.cpp` with the native panel on a
Mac), the theme, the language, `say` and the login-shell `PATH`. `macos/` holds the app's Info.plist and icon. `src/streamparser.cpp` turns Claude's
stream-json into chat events and plain-words tool lines, `src/backend.cpp` runs Claude and keeps the chat, `src/kit.cpp` runs the Jarvis kit's commands for the views, and the
QML files are the window. `tests/fixtures/` holds recorded (scrubbed) Claude output.
