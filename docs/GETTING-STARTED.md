# Getting started with Jarvis

One page, plain English. Read this after setup ([START-HERE.md](START-HERE.md)). For what to type on day one, see
[FIRST-10-MINUTES.md](FIRST-10-MINUTES.md) (or run `jarvis tips`).

## 1. Two places to talk to Jarvis

| | **Quick box** | **Jarvis terminal** |
|---|---|---|
| Where | The text box in the bar panel, the `SUPER + ALT + J` prompt, and voice (`SUPER + ALT + V`, "Hey Jarvis") | A Claude Code window: the panel's **Chat** button, or run `jarvis-session` |
| For | One-shot desktop commands: "open Spotify", "volume up", "mute", "focus for 25 minutes", "any jobs running?" | Real work: questions about your code, plans, anything with back-and-forth |
| Memory | Each line starts fresh (it remembers only the last 3 minutes, for "yes" / "the second one") | A long-lived session that keeps the whole conversation |

If you type real work into the quick box, it doesn't dead-end any more: it hands your message to the Jarvis
terminal. If that terminal is already open, the message is typed in for you (needs `wtype`). Otherwise the terminal
opens and your message is on the clipboard: paste it in with `Ctrl + Shift + V`.

**Rather not use a terminal?** **Jarvis Chat** is the Jarvis terminal as a normal chat window: a list of past chats,
replies formatted as they arrive, Jarvis's steps as small grey lines ("Reading notes.md"), paste or drop files to
attach them, a microphone (Superwhisper) and read-aloud button. Install it once with `./install.sh --build-apps`
(or `modules/desktop/apps/jarvis-chat/bin/install`; it asks for your password), then open **Jarvis Chat** from the
launcher (`SUPER + SPACE`). Each chat is its own Claude Code session, run in `~/Work` (change it in Settings).

Bigger one-off jobs said to the quick box ("research…", "draft an email to…", "look into…") still go to a background
job (`jarvis-do`), which reports back by voice and notification.

## 2. Agents: one per product repo

1. Add it to `~/.config/jarvis/agents.json`, e.g. `{ "pdm": { "title": "PDM", "short": "pdm", "repo": "~/Work/my-repo", "product": "My product" } }`.
2. `jarvis-agent seed pdm` once: it reads the repo and starts its notes.
3. Give it work: `jarvis-agent run pdm "fix the broken price filter"`, or say "tell the PDM agent to…".
   It runs in the background on a branch in its own working copy, opens a PR into `dev`, and never merges or deploys.

See what's going on:

| Command | Shows |
|---|---|
| `jarvis-agent list` | every agent, its repo and session |
| `jarvis-agent open pdm` | the agent's own session, as a chat in Jarvis Chat (add `--terminal` for a terminal), to talk to it directly |
| `jarvis-jobs` | recent background jobs (⏳ running, ✅ done); `jarvis-jobs open <id>` opens a report |
| The bar panel | jobs running (top line), **Sessions** (one button per agent), **Jobs**, and the work view (PRs to review, backlog items to start) |

### Your scheduled agents

Agents that run on a timer (a systemd user timer named `jarvis-*`, launchd on a Mac) are listed by `jarvis-agents`,
and shown in Jarvis Chat's **Agents** tab (`jarvis agents` opens it). Its three layouts are **Map** (the agents in
blocks around the core), **Cards** and **List**, in either look: **Plain** (Jarvis Chat's own colours, light or dark)
or **HUD** (dark, cyan, monospace). Plain is the look everyone starts with, and nothing switches you to HUD by itself
(if the in-between version of the tab had already switched you to HUD, you are put back on Plain once); once you pick
HUD, it stays. The switch is in the tab, or `jarvis-agents settings theme plain|hud`; your blocks and
the look are kept in `~/.config/jarvis/agents-view.json`.

These are not the product agents (one Claude per product repo, which work on a branch and open pull requests:
`jarvis-agent list`, `jarvis-agent run <name> "task"`). "My agents" usually means the scheduled ones, and every
Jarvis session knows the difference.

| Command | Does |
|---|---|
| `jarvis-agents list` | every scheduled agent: running, ok, failed, idle or off; last and next run; the last report in one line |
| `jarvis-agents ask <id> "…"` | a quick answer from that agent. On its own a reply may change only that agent's brief; a job or a bigger change it proposes waits for your **Yes, go ahead**, and so does a note for another agent unless you let notes go ahead (`jarvis-agents settings notes on`) |
| `jarvis-agents run <id>` | runs it now |
| `jarvis-agents enable <id>` / `disable <id>` | switches it on or off on this computer (**Switch on** / **Switch off** in its panel). Moving an agent to another computer: switch it off here first, then on there; anything that sends must run on one machine |
| `jarvis-agents say` | one sentence about all of them ("how are my agents doing?" by voice) |
| `jarvis-agents log <id>` | what that agent printed on its last runs (its journal; on a Mac its log file). Only reads |
| `jarvis-agents review` | a read-only review of your agents that suggests small improvements (**Get suggestions** in the tab). Approve or skip each in the tab; questions always wait for you, and only **Yes, go ahead** (or the answer you pick) lets one happen. An approved change runs no code and may edit only that agent's brief, and its own script only for an improvement you approved when nothing else runs that script. A change that leaves the brief asking for something risky (sending, spending, deleting, going live) is undone and asked about instead. Connector tools (Gmail, Calendar and any other) count by what they do. These jobs and the quick replies don't take on your own allow rules and get no connector tools |

**The same agent on two computers.** Give it the same id on both, and its scheduled runs take turns: the first computer
to claim the hour in the agent's GitHub repository runs, the others skip that hour and say so in their log
(`jarvis-agents log <id>`). It is per hour: a laptop that wakes later can still catch up a run it missed. `jarvis-claim list`
shows the repository each agent asks; "-" means none, so it runs on every computer where it is on. To give it one, or to
turn this off for an agent, write `~/.config/jarvis/agent-repos.json` on each computer:
`{"leads": "owner/repo", "notes": false}`. Two people whose agents have the same id and the same repository share the
hour too. Runs you start by hand always run.

The review can run by itself on weekdays at 12:15: `systemctl --user enable --now jarvis-agents-review.timer`.

**New Agent…** in the tab: on a Mac it opens a list of ready-made agents (Slack to tasks, Email replier, Call report
after a meeting and others) that you switch on in one click, with **Describe Your Own…** for anything else; they
read, draft and list, and never send or delete by themselves. **Templates**, next to Map, Cards and List, is the
same list as a page: search it, and use **Customise…** to give one your own name, times and notes before it starts. From a terminal: `jarvis-routine templates` and
`jarvis-routine add --template <key>` ([docs/MAC.md](MAC.md#ready-made-agents-templates)). Where `jarvis-routine`
isn't installed (Omarchy without Jarvis for Mac), New Agent… puts "Make me a new scheduled agent that" in the chat
for you to finish, as before.

## 3. Checking your install: `jarvis doctor` and `take`

- `jarvis doctor` (same as `jarvis-kit doctor`) checks packages, your Claude and GitHub logins, the voice, keys,
  plugins and background units, and ends with a numbered list of plain fixes. Its **Your edits** section lists kit
  files you've changed. Run it first whenever something looks wrong.
- `jarvis-kit take <name>` (e.g. `jarvis-kit take voice-command`) throws away your edited copy of a kit file and puts
  the kit's version back, so fixes reach you again. Yours is backed up first.
- `jarvis-kit update` gets the latest kit now (it also updates itself at 09:00 and 14:00).

## 4. Voice

- Hold `SUPER + ALT + V`, talk, let go. Or say "Hey Jarvis" if you switched the wake word on.
- **The mute key is `SUPER + .`**: it stops Jarvis talking at once. To keep it quiet, say or type "mute" ("talk to me" undoes it) or press `SUPER + SHIFT + H` (H for hush).
- `SUPER + SHIFT + P` turns camera and mic listening off.
- Words it mishears: add them to `~/.config/jarvis/names.md`. No voice at all: `jarvis-kit setup-voice`.

## 5. Where your edits go

- Your settings: `~/.config/jarvis/kit.env` (then run `jarvis-kit render`), `persona.md`, `names.md`,
  `agents.json`, and `~/.config/voice-command/shortcuts.md`. Updates never overwrite these.
- Scripts in `~/.local/bin` and the panel in `~/.config/omarchy/plugins/` are kit files. You can edit them, but then
  updates skip them (doctor lists them) until you `jarvis-kit take` them back.
- Don't edit inside `~/Work/jarvis-kit` itself: updates wait until those changes are committed or undone.
- Want a change everyone gets? Ask in the Jarvis terminal to make it in the kit and push it.

## 6. When something seems stuck

| Symptom | Try |
|---|---|
| Jarvis keeps talking | `SUPER + .` (or right-click the island at the top) |
| "Still working on the last command." | The previous quick command is still running; wait a moment, then `SUPER + .` |
| The quick box answered something odd | It's one-shot. Open the Jarvis terminal (**Chat**) and ask there |
| A job or agent seems to hang | `jarvis-jobs`; `systemctl --user list-units 'jarvis-agent-*'`; agent logs are in `~/.local/share/jarvis/agents/<name>/runs/` |
| Stop every Claude call right now | `jarvis-ctl pause` (add `--stop` to stop running agents too); `jarvis-ctl resume` later |
| Something else | `jarvis doctor`, then `~/.local/state/voice-command/log.txt` for voice and the quick box |
