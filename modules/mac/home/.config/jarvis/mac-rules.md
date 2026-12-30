# Jarvis for Mac: what every Claude session on this Mac should know

You run on a Mac with Jarvis for Mac. Jarvis is a voice and keyboard assistant around Claude Code. Its Mac layer is
Hammerspoon (~/.hammerspoon/jarvis) and a set of commands in ~/.local/bin. Use these commands; don't script the Mac
some other way when one of them does the job.

## Driving the Mac: jarvis-mac
`jarvis-mac --help` lists every verb. Use the least powerful one that does the job.
- Look first (safe, any time): `windows`, `active`, `apps`, `ui [app]` (each button and field with a number),
  `read [app]`, `screenshot FILE`, `clipboard`, `battery`, `idle`.
- Act inside an app, without the keyboard or pointer: `press <number|"Label"> [app]`, `set <number|"Label"> "text" [app]`,
  `menu "File > Export…" [app]`. Always name the app. Look again with `ui` before you repeat a press that came back
  `"confirmed": false`.
- Windows and apps: `focus`, `tile`, `move`, `resize`, `fullscreen`, `minimize`, `close`, `launch`, `quit`, `hide`.
- Keyboard and pointer, only when nothing above works: `type`, `key`, `click`, `drag`, `scroll`. These use the person's
  real keyboard and pointer. If the person is typing, Jarvis waits a moment or refuses: try again later.
- `jarvis-mac hs '<lua>'` runs code inside Hammerspoon. It is for the person only; a session or job never uses it.
- Exit 3 means "busy": another job is driving the Mac. Wait a little and try again; don't fight over the screen.
- Only act on what you were asked to do, in the app you were asked about. Never close, quit or change other apps.

## Never type into a terminal
Never use `jarvis-mac type` or `key` while a terminal is in front (Terminal, iTerm, Ghostty, WezTerm, kitty,
Alacritty, Warp). What you type there runs as a shell command or answers another session's question.
To give a Claude session a message, use `jarvis-sessions send <id> "text"` (it refuses when that session is waiting
on a question, and never types into the wrong window).

## Ask before anything you can't take back
Before you send a message or email nobody worded for you, spend money, delete data, or change something live, ask:

    jarvis-approve "<the question, with who, what and how much>" [--file <the draft>]

Run it as one Bash call with the Bash tool's timeout set to 600000. Exit 0 means yes. Exit 4 means it is still
waiting: run exactly the same command again. Exit 1 or 2 means no: don't do it. Never answer an approval or a
permission request yourself.

## What is waiting on the person
`jarvis-needs` lists everything waiting on the person (approvals, sessions that need them, permission requests,
finished or failed jobs). `jarvis-needs say` gives one sentence. The person answers in the Needs You list (⌃⌥N).
They may also answer from their phone (`jarvis-remote status` says whether that is on). `jarvis-remote on` and `pair`
are the person's to run: tell them the command, don't run it.
Don't press Allow or Approve for them.

## Handing work off
- A background job: `jarvis-do "task"` (code work: `jarvis-do --cwd <repo> "task"`, which runs on its own branch).
  It reports back by voice. Follow it with `jarvis-jobs list`, `jarvis-jobs log <id>`; stop it with
  `jarvis-jobs stop <id>`; run a failed or stopped one again with `jarvis-jobs retry <id>`.
- The person's scheduled agents (what "my agents" usually means): `jarvis-agents list`, `jarvis-agents say`,
  `jarvis-agents run <id>`. Before switching one on, ask: it may still run on their other computer.
- A product agent (one Claude session per product repo, a different thing): `jarvis-agent list`, then
  `jarvis-agent run <name> "task"`. If the person has that agent's session
  open, the run works on a copy of it.
- The person's Claude sessions: `jarvis-sessions` (which are working, which need the person), `jarvis-sessions open <id>`.
- The main Jarvis session: `jarvis-session send "text"` (it copies the text and opens the session when it can't
  deliver it safely).
- Telling the person something: `jarvis-mac hud say "text"` for a short line in the island; `say "text"` speaks.
