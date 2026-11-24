# Usability audit, 24 Nov 2026

I walked through the kit as a first-time user coming from a Mac: README, then GETTING-STARTED.md, then
start-here-mac.md, then `./install.sh`. I ran the installer interactively in a fake terminal against throwaway home
folders, plus `--dry-run` on a real one. Nothing on a real machine was changed.

## Where a non-developer got stuck

**Finding the start**
1. Three entry pages, and each says to read another one first. README says read start-here-mac, then GETTING-STARTED.
   GETTING-STARTED says read it after installing. start-here-mac puts the install at the very end (section 6).
2. README opens with Arch, Hyprland, systemd user units, QML plugins, Kokoro and `claude -p`. A partner has stopped
   reading by line 3.
3. No page said what you need before you start: a Claude account, a GitHub account in the org, the GitHub login.

**Before the installer**
4. The clone command was `git clone git@github.com:...` (SSH). That needs an SSH key added to GitHub, which nobody
   explained. The repo is private, so an HTTPS clone needs a GitHub login too. `gh auth login` was never mentioned.
5. "Log in to Claude Code (`claude`)" assumed Claude Code was installed and that you'd know how to log in.
6. Nothing said how to paste into a terminal (`Ctrl + Shift + V`), and `Ctrl + V` silently does nothing there.

**The installer**
7. 20 questions on a first run: name, voice id (from a list of ten codes like `bf_isabella`), voice name, modules,
   seven work settings ("Vercel team slug", "GitHub org of your product repos"), nine optional units ("Watcher every
   10 min: PR conflicts → agent…", `jarvis-release.timer` with no description), the live background, plus one
   skip/replace/keep question for every key that clashes.
8. Missing packages were listed by command name (`pw-dump (work)`) with no install command, then "Continue anyway?".
9. The voice (Kokoro model) and the Jarvis Chat window were separate steps after the install. Jarvis Chat is the
   non-terminal way in, the one non-developers need most, and it was hidden behind `./install.sh --build-apps`.
10. The end of the install said "Next: jarvis-kit doctor". No "open this, type that".

**The doctor**
11. Failures said "missing" with no fix. One check pointed to "see the README: sudoers line for Jarvis", which isn't in
    the README. That check also counted as a failure for everyone, so a fine install never said "All good".
12. It didn't check what actually blocks people: is Claude Code logged in, is GitHub logged in, is this Omarchy.
13. The verdict was "3 thing(s) to look at", with the problems scattered through 60 lines above it.

**Day one**
14. No page said what to type. GETTING-STARTED explains the quick box vs the terminal, but not "here are ten useful
    things to ask", and nothing was aimed at a partner or salesperson.
15. Too many names for the same thing: quick box, Jarvis terminal, Jarvis session, Jarvis Chat, island, HUD, panel.
16. The docs say `SUPER + SHIFT + M` mutes Jarvis. On a stock Omarchy that key is already Music, and the installer
    skips clashing keys, so the documented mute key doesn't work.
17. No single command to remember: `jarvis-kit`, `jarvis-ctl`, `jarvis-session`, `jarvis-agent`, `jarvis-jobs`…

## What I fixed

- **[START-HERE.md](START-HERE.md)**: one page, seven numbered steps (terminal, Claude login, GitHub login, download,
  install, Gmail/Calendar, say hello). Each says what you should see and what to do if you don't. It explains pasting
  in a terminal and has a five-word glossary (terminal, Claude Code, repo, agent, PR). README, GETTING-STARTED and
  start-here-mac all point to it first. The clone is now `gh repo clone` after `gh auth login`, so no SSH keys.
- **[FIRST-10-MINUTES.md](FIRST-10-MINUTES.md)**: tell it who you are, try the quick box, then a partner/sales list
  (calendar prep, client email status, follow-up drafts, notes into a proposal, "what changed this week", asking an
  agent for a change) and a developer list (set up an agent, fix a bug via PR, PRs to review, explain code, night
  list). Also what happens on its own and how to stop it. Every quick-box phrase in it was checked against the
  shortcuts.
- **Installer, recommended setup by default.** Interactive installs now ask **two questions**: first name and one line
  about what you do (that line goes into the persona, which was asking every user for it anyway). Then: modules core,
  agents, work, desktop; voice `af_heart`; live background on; optional units off; keys you already use stay yours.
  `./install.sh --custom` brings back every question. `--yes`, profiles and the server are unchanged.
- **Missing packages** are offered as one `omarchy pkg add …` (one password prompt). Things that aren't packages get
  a plain line: the Claude Code install command, `omarchy update` for a too-old Omarchy, and so on.
- **The voice downloads during the install**, and it **offers to build Jarvis Chat**, the Alt+Tab switcher and swipes,
  installing their build tools first. Both happen only on an interactive install into your own home folder (never in
  tests, `--yes`, dry runs or updates). `--no-setup-voice` skips the download.
- **The install ends by running the doctor's summary**, then a "Next" list: open Jarvis Chat, the voice keys,
  `jarvis tips`, `jarvis doctor`.
- **Doctor**: every failure carries a plain fix, and the run ends with a numbered "N things to fix, in this order"
  list. New checks: Omarchy present, Claude Code installed and logged in, GitHub logged in (agents/work), a background
  unit that crashed ("ask Jarvis: why did X fail? fix it"). Notes (not failures) for: no "about you" line yet,
  Gmail/Calendar connectors, keys skipped because you already use them, Jarvis Chat not built, voice muted.
  Passwordless sudo is now an optional note with the actual one-line sudoers command. `jarvis-kit doctor --summary`
  prints only the list (the installer uses it).
- **`jarvis`, one command to remember**: `jarvis` opens Jarvis Chat (or the Jarvis terminal, or plain `claude`),
  `jarvis "open Spotify"` is the quick box, `jarvis tips`, `jarvis start`, `jarvis doctor`, `jarvis update`,
  `jarvis pause` / `resume`.
- The mute-key docs now say to say "mute", with `SUPER + SHIFT + M` only where Music doesn't already have it.
- Tests: the doctor's numbered fix list and `--summary`, the `jarvis` command, the docs shipping with the installed
  kit, and an interactive install in a fake terminal that must ask no more than two questions and install no voice or
  apps outside your own home folder.

## What's left

- **Gmail/Calendar connectors can't be checked locally.** The doctor only reminds you. A real check would need a
  Claude call. Worth adding to the morning brief: if it can't read the calendar, say so plainly.
- **The mute key.** Either make `SUPER + SHIFT + M` a deliberate replacement of Omarchy's Music key, or move mute to
  a free key. That's a decision for whoever owns the keys, so I didn't change it.
- **The work module switches on Discord alerts** for everyone, even people who don't use Discord. Harmless, but it
  should check for Discord first, or be off unless `JARVIS_DISCORD_CONTACT` is set.
- **Superwhisper's first run.** Push-to-talk does nothing until Superwhisper has picked a microphone and model. The
  doctor can see it's installed, but not that it's set up. `superwhisper doctor` could feed into ours.
- **Too many names.** Quick box / Jarvis terminal / Jarvis session / Jarvis Chat should become two: "quick box" and
  "Jarvis Chat" (the terminal being Jarvis Chat without the window). That means renaming in the panel and docs.
- **README is still reference-heavy.** It now opens with a pointer to START-HERE. A shorter README with the module
  table moved to its own reference page would help more.
- **Untested on a truly fresh Omarchy.** I tested in throwaway home folders on an existing install. The first real run
  on a new laptop (the password prompts, the app builds, `gh repo clone` permissions) should be watched once.
