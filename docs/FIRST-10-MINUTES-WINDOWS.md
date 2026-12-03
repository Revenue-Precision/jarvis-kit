# Your first 10 minutes with Jarvis on Windows

Jarvis for Windows is new. Try it first on a **throwaway Windows** (Windows Sandbox or a virtual machine), never on a
PC whose setup you rely on, until the real-install checks at the end of [WINDOWS.md](WINDOWS.md) have passed there.
The keys are all **Windows key + Alt (Win+Alt) plus one more key**.

## 0. A throwaway Windows to try it in

**Windows Sandbox** (Windows 10/11 Pro or Enterprise) starts a clean Windows that is wiped when you close it.

1. Once, with admin rights: Start › "Turn Windows features on or off" › tick **Windows Sandbox** › restart.
2. On your own PC, in Git Bash, in the kit folder:

   ```bash
   bash tests/windows-sandbox.sh
   ```

   It writes `jarvis-sandbox.wsb` and says where. It changes nothing on your PC and starts nothing.
3. Double-click `jarvis-sandbox.wsb`. The Sandbox opens a PowerShell window in `C:\jarvis-kit`, with your PC's Git and
   Python lent to it read-only (a Sandbox has no winget to install them). Nothing in the Sandbox can write back to
   your PC.

A virtual machine (Hyper-V, VirtualBox) works too: copy the kit folder in and carry on from step 1 below.

## 1. Install

First Claude Code, in PowerShell: `irm https://claude.ai/install.ps1 | iex`, then run `claude` once and sign in.
Then, in PowerShell, in the kit folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
```

- It installs what's missing, for you only: Git for Windows, Python 3, jq, the GitHub CLI. With no winget (the
  Sandbox) it downloads jq itself and checks it against jq's published checksum.
- Then it runs the kit's installer in Git Bash: it asks your name, copies Jarvis's files into your home, makes its
  scheduled jobs (Task Scheduler, folder **Jarvis**) and adds its hooks to Claude Code.
- `-Check` only says what's missing; `-DryRun` says what it would do. Neither changes anything.
- Already use Claude Code with other tools' hooks, or your own `~/.claude/CLAUDE.md`? Then Jarvis leaves both files
  exactly as they are, keeps its own Claude runs away from those hooks and switches on only the talk key. Run
  `-DryRun` first to see it; [WINDOWS.md](WINDOWS.md#next-to-another-claude-code-setup) has the flags that allow more.

## 2. Check it

Open **Git Bash** and run:

```bash
jarvis-kit doctor
```

It checks Python, the scripts, Claude Code and its sign-in, the hooks, every scheduled job in Task Scheduler, the keys
and the voice, and ends with a numbered list of what to fix. Run it again until the list is empty (or only says
"optional").

## 3. Tell it who you are

In Git Bash, run `jarvis`. Type to it like you'd message a smart colleague:

> Add to my Jarvis persona (~/.config/jarvis/persona.md): I'm a partner. I handle sales, proposals and client calls.
> Keep answers short. I'm not a developer, so explain tech things in plain words.

It remembers this from now on.

## 4. Talk to it

The keys start at your next login (or now: `systemctl --user start jarvis-talkkey.service`).

**Hold Win+Alt+V, speak, let go.** A notification says *Listening…*, then Jarvis answers out loud. Try:

- "open Notepad", "open Spotify"
- "volume to 30", "next song"
- "what's on my list?"
- "remind me to call the accountant tomorrow"

Speech to text needs one download first: `jarvis-kit setup-stt` (about 160 MB: whisper.cpp and its model, both
checked against their published checksums). Jarvis's own voice is another: `jarvis-kit setup-voice` (about 350 MB);
until then it speaks with Windows' voice.

Anything longer than a one-liner goes in `jarvis` (step 3), or straight to a background job:
`jarvis-do "research the three cheapest 1 TB SSDs"`.

## 5. Needs you

`jarvis-needs` lists everything waiting for your yes: an agent stopped on a question, a draft waiting for your OK, a
finished report, a Claude Code session asking permission. Notifications with buttons (Approve, Reject) answer the same
list. Nothing goes out without your yes. `jarvis-sessions` lists every Claude Code session on the PC and what it's doing.

## 6. What happens on its own

- **Morning brief:** the first time you unlock after 07:00 it reads you your day (opens as a page in your browser).
- **Meetings** (work module): a heads-up before each one; during a call Jarvis stays quiet and pauses your music.
- **Day wrap:** at 18:00, weekdays.

Turn any of these off by asking: "turn off the day wrap".

## Good to know

| Key | What it does |
|---|---|
| Win+Alt+V (hold) | Talk: speak, let go. A quick tap keeps listening until the next tap |
| Win+Alt+. | Stop talking (and throw away a recording) |
| Win+Alt+H | Mute or unmute the voice |
| Win+Alt+P | Jarvis's microphone off or on |

- **Change a key** in `~/.config/jarvis/kit.env`, e.g. `JARVIS_WIN_KEY_TALK="ctrl+alt+space"`, then
  `systemctl --user restart jarvis-talkkey.service`. `jarvis-talkkey keys` shows them.
- **Nothing listens all the time.** The microphone opens only while the talk key is down.
- **Pause everything:** `jarvis-ctl pause` stops every Claude call until `jarvis-ctl resume`.
- **Not on Windows yet:** the island and tray, typing to Jarvis in a pop-up box, "look at this", the wake word,
  Jarvis Chat. [WINDOWS-CAPABILITIES.md](WINDOWS-CAPABILITIES.md) has the list.

## Taking it out again

```bash
jarvis-kit uninstall
```

removes every file it installed, every task it made in Task Scheduler (and the Jarvis folder there, once empty), its
hooks in `~/.claude/settings.json` and its line in `~/.claude/CLAUDE.md` (the rest of both files stays). Your data
(tasks, jobs, briefs, what Jarvis said) is kept. To delete that too, on a test or throwaway machine:

```bash
jarvis-kit uninstall --purge
```

Then nothing of Jarvis is left in your home except your briefs folder and your repos. The tools `install-windows.ps1`
added (Git, Python, jq, the GitHub CLI) stay, as other programs may use them: `winget uninstall --id jqlang.jq` and so
on, or Settings › Apps. In the Sandbox, just close it.
