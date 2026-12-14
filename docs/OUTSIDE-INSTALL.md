# The five team settings: what each does, and its switch

Jarvis is built by a small team for their own work, and shared so anyone can use it. A first install is a **team
install** (`JARVIS_TEAM="1"` in `~/.config/jarvis/kit.env`): the five things below are on. Each has its own switch, in
Jarvis Chat › Settings › Advanced › Team or with `jarvis-ctl set <name> on|off`, and an update leaves every switch
where you put it.

| Name | What it does when on |
|---|---|
| `work` | The work module: a Gmail and Calendar morning brief, a meeting reminder, a backlog and a night shift at 02:00. |
| `updates` | Fetches and installs the newest Jarvis twice a day. |
| `trust` | Every folder under your work folder is trusted for Claude Code, so it never asks there. |
| `send` | A background job may send an email, reply, or change the calendar when your request asks for it. Off, it drafts. |
| `pushrule` | A line in `~/.claude/CLAUDE.md` tells Claude to commit and push its Jarvis changes to the kit. Only useful if you can push there: switch it off if you can't. |

`./install.sh --no-team` (on a Mac `./install-mac.sh --no-team`) starts with all five off: an **outside install**
(`JARVIS_TEAM="0"`). The rest of this page describes that.

| Off in an outside install | What it would do | Switch it on |
|---|---|---|
| Pushing to the kit | A line in `~/.claude/CLAUDE.md` tells every Claude session to commit and push its Jarvis changes to the kit's repo. You can't push there, so the line isn't added. | Not for outside installs. To share a change, send it as a pull request from your own fork: `jarvis-contribute send "What it does"` (it shows the change and asks first). `jarvis-ctl set contribute on` has Claude offer that whenever it improves Jarvis; off until you switch it on. See [CONTRIBUTING](CONTRIBUTING.en.md). |
| Automatic updates | Twice a day (09:00 and 14:00) the kit fetches what is new and installs it without asking. | `systemctl --user enable --now jarvis-kit-update.timer` |
| Trust for your work folder | Every folder under your work folder (`~/Work` unless you changed `JARVIS_WORK_DIR`) is marked as trusted for Claude Code, so it never asks "Do you trust this folder?" there. | `systemctl --user enable --now jarvis-trust.path jarvis-trust.timer` |
| The work module | A Gmail and Calendar morning brief, a meeting reminder, a backlog and a night shift at 02:00 that does tasks you gave to Claude. It uses your Claude plan every hour on weekdays and expects the Gmail and Google Calendar connectors. | `./install.sh --modules core,agents,work,desktop` (on a Mac: `./install-mac.sh --modules core,agents,work`) |
| Email sent by background jobs | A background job (`jarvis-do`, a routine, the night shift) may send an email, reply, or add and change calendar events when your request asks for it. Off, it writes drafts and tells you. | Add `JARVIS_DO_SEND="1"` to `~/.config/jarvis/kit.env` |

On a Mac the `systemctl` lines work as written: Jarvis brings a stand-in that turns them into macOS background items.
To switch one off again, use the same line with `disable` in place of `enable`.

## News about Jarvis, if you want it

At the end of a first install, and once in the set-up window on a Mac, Jarvis asks whether you want an email when there is
news about Jarvis. Press Enter (or No Thanks) and it never asks again. If you type an address, that address, your system
("mac", "linux" or "windows") and your language are sent to jarvis-kit.com, and nothing else. `jarvis-hello send <email>` does the same
later; `JARVIS_HELLO="0"` in `~/.config/jarvis/kit.env` switches the question off. An install made before this question existed is never asked.

## Updating

Nothing updates by itself. When you want the newest Jarvis, run:

```sh
jarvis-kit update
```

It fetches the kit, installs what changed, keeps every file you edited, and says what it did. `jarvis-kit update --check`
only lists what is new.

## Folders Jarvis still trusts

Without the trust timer, Jarvis marks one folder as trusted at a time: the folder you start a job or an agent in. That
is what lets a background job run there without stopping at Claude Code's question. Folders you never hand to Jarvis
are not touched.

## What Jarvis Chat is allowed

Jarvis Chat starts Claude Code in its `auto` permission mode: Claude decides which steps are safe to take without
asking, and asks for the rest. It is never started with permission checks switched off.

## Becoming a team install

If you join the team: `./install.sh --team` (on a Mac `./install-mac.sh --team`). Back again: `--no-team`. An install
made before this choice existed counts as a team install and keeps everything it had.

## Removing Jarvis

`jarvis-kit uninstall` removes every file it installed, puts back the ones it replaced, switches off its background
jobs and takes its lines out of `~/.claude/CLAUDE.md`, `~/.hammerspoon/init.lua` and your shell's login file.
