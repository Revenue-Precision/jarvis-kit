# Jarvis Chat

![Jarvis Chat answering "What's on my calendar today?"](docs/screenshot.png)

A plain chat window over Jarvis, for people who would rather not use a terminal. Jarvis is Claude Code (the
`claude` command) set up the way the Jarvis kit sets it up: it can read your calendar and email, check on your
agents, and work with the files in your working folder.

- Type a message and press Enter. Replies appear as they're written, formatted, with a copy button on code.
- What Jarvis is doing shows as small grey lines ("Reading notes.md", "Searching the web…"). Click one to see the
  details.
- Past chats are in the list on the left. Each one keeps its Claude Code session, so Jarvis remembers it.
- Paste or drop an image or a file to attach it. The microphone button dictates with Superwhisper, and the speaker
  button reads replies aloud with the Jarvis kit's `say`.
- It follows the Omarchy theme and language (English and Portuguese so far).

## Install

```sh
bin/install     # builds and installs the package (makepkg asks for sudo)
```

Then open **Jarvis Chat** from the app launcher (`Super + Space`). It needs Claude Code installed and signed in once
(run `claude` in a terminal the first time).

## How it talks to Claude

Each message runs

```sh
env -u CLAUDE_CONFIG_DIR OMARCHY_AGENT_CLAUDE_HOME= \
  claude -p --output-format stream-json --verbose --include-partial-messages \
         --permission-mode auto [--resume <session id>]
```

in the chat's working folder (default `~/Work`, changed in Settings), the same way `jarvis-session` starts the Jarvis
terminal. The message goes in on stdin. The first reply's `init` event gives the session id, which is saved with the
chat and resumed for every later message. If Claude no longer has that session, the app says so and starts a fresh
one.

Chats are kept in `~/.local/share/jarvis-chat/conversations/` (one JSON file each, written atomically), pasted
images in `~/.local/share/jarvis-chat/attachments/`, and settings in `~/.config/jarvis-chat/settings.json`.

## Shortcuts

| Key | Does |
|---|---|
| Enter | Send |
| Shift+Enter | New line |
| Esc | Stop Jarvis, or close what's open |
| Ctrl+N | New chat |
| Ctrl+K | Search chats |
| Ctrl+O | Attach files |
| Ctrl+V | Paste text, an image, or files |
| Ctrl+D | Dictate with Superwhisper |
| Ctrl+B | Show or hide the chat list |
| Ctrl+, | Settings |
| ? (when not typing), F1, Ctrl+/ | Show the shortcuts |
| Ctrl+Q | Quit |

Plain Q doesn't quit, since it would quit while you type.

## Develop

```sh
bin/build       # build/jarvis-chat
bin/test        # the stream-json parser, chat storage, session ids, theme and language, offscreen
```

C++ and Qt Quick, built with qmake6, in the style of Omarchy's own apps. `src/streamparser.cpp` turns Claude's
stream-json into chat events and plain-words tool lines, `src/backend.cpp` runs Claude and keeps the chat, and the
QML files are the window. `tests/fixtures/` holds recorded (scrubbed) Claude output.
