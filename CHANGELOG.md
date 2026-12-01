# Changelog

## [Unreleased] - 2026-11-16

### Added
- **`jarvis-import`** (mac; `./install-mac.sh --import EXPORT`): brings a Jarvis exported from Omarchy onto a Mac, for one person only. Settings merged (the Mac keeps its own modules, paths and Mac-specific files, yours put beside them as `.omarchy`), persona, names, agents and briefs copied, your own scripts set up to run on a Mac, your own schedules put in place but **not switched on** (anything that sends must run on one machine), the kit's own scripts never replaced (a differing copy of yours is kept aside), Linux home paths rewritten, links left out, nothing run; folders 700 and files 600; a dry run; a report of what is still to do (tokens, secrets.env, sign-ins). `docs/MAC.md`, "Coming from Omarchy".
- **Jarvis for Mac** (new `mac` module, `./install-mac.sh`, [docs/MAC.md](docs/MAC.md)). The same Jarvis on macOS 13+: voice (hold `⌃⌥V`), the quick box (`⌃⌥H`), jobs, briefs, tasks, focus, look-at-this, agents and the work module. Hammerspoon replaces Hyprland and the Omarchy shell (keys, an island under the notch, a menu-bar panel); `jarvis-mac` drives the Mac (windows, apps, and buttons, fields and menus inside apps through Accessibility, so your pointer stays yours); launchd agents are made from the kit's own unit files, so `systemctl --user enable --now <timer>` works on both systems; speech to text is whisper.cpp on the Mac (`jarvis-kit setup-stt`) and the voice is Kokoro, or the Mac's own until that is downloaded. Jarvis Chat is built with Homebrew's Qt (`jarvis-kit apps`). New on a Mac: **Needs you** (`⌃⌥N`, `jarvis-needs`: approvals, agent decisions, Claude Code sessions waiting on you, finished jobs, PRs to review, one click each), **`jarvis-approve`** (jobs and agents ask before anything that sends, buys or deletes), **`jarvis-sessions`** (every Claude Code session and what it's doing, from hooks added to `~/.claude/settings.json`) and **routines** (`jarvis-routine add "chase late invoices every Monday at 9"`, or a watched folder). **Opt-in by nature:** the mac module is added only when the installer runs on macOS and can't be picked on Linux; Omarchy and server installs are byte-for-byte what they were (`tests/mac.sh` checks it). Not on a Mac yet: Discord alerts/replies, the crash fixer; gestures are experimental. Built and tested without a Mac to hand (pretend-Mac installs and a Hammerspoon mock): `docs/MAC.md` has the first-run checklist for a real one.
- **Jarvis for Mac, made at home on a Mac** (mac module only; nothing changes on Omarchy or the server). A review of every surface a Mac user sees, and of every Hammerspoon and macOS call against Hammerspoon's own source:
  - **Set-up window** ("Welcome to Jarvis", opens by itself the first time; later Jarvis menu › Set Up Jarvis…, `jarvis setup`): a button for each thing macOS has to allow (Accessibility, Microphone, Screen Recording) with a tick the moment it is allowed, Sign In for Claude, Download for the speech model and the voice, and four keys to try. No Terminal needed. When Accessibility is allowed Jarvis restarts Hammerspoon itself.
  - **Keys** that are free on a Mac and easy to remember: `⌃⌥V` talk, `⌃⌥H` type ("Hey Jarvis"; was `⌃⌥J`, which Rectangle and Magnet use), `⌃⌥L` look at this (was `⌃⌥⇧J`), `⌃⌥N` Needs you, `⌃⌥.` stop, `⌃⌥⇧M` mute (was `⌃⌥⇧H`), `⌃⌥⇧P` privacy. A key macOS or your own Hammerspoon setup already uses is left alone and listed (Jarvis menu › Settings › Keyboard Shortcuts, `jarvis-mac keys`, the doctor). Hold-one-key-to-talk tells Right Option from Left and waits a moment, so typing an accent never starts the microphone.
  - **The island**: a black capsule under the notch in macOS's own colours, words instead of emoji ("2 need you · 1 job running · Pricing review in 12 min"), "Listening…" the instant the keys go down, short lines such as "Muted." shown there instead of as notifications, visible over full-screen apps (where it only appears while Jarvis is active). One notification per answer at most, where a voice command used to make four.
  - **Needs you**: light and dark, a picture and plain words for each kind of thing, arrow keys and Return (Return only acts on a row you chose: a stray Return never approves), the count as a number beside the menu-bar icon.
  - **The Jarvis menu**: a J in a ring that macOS tints for light and dark menu bars (macOS remembers where you drag it), Mac-style menu with what Jarvis is doing on top, status dots for sessions and jobs, Settings (the keys as they are, Display, Edit Settings…) and Check Jarvis….
  - **It follows the Mac**: light or dark, Reduce Motion, Increase Contrast, Reduce Transparency; Open at Login is set once and then left to you; the privacy key only brings back what was on (it used to switch the wake word and camera on when nothing was).
  - **Fixed before a first real Mac hit them** (found by reading Hammerspoon's source): hold-to-talk froze Hammerspoon for good (scripts now write their output to files, never Hammerspoon's pipes); `jarvis-mac` gave up after 4 seconds and then did some things twice, could swallow a loop's input, and made Hammerspoon's "launch it now?" alert appear; `press` always said it worked; `set` could type over the document you were in; `quit Code` could quit Xcode; screenshots without Screen Recording were pictures of the wallpaper; the reading window sat above everything; the island could vanish on a quick change; the lock flag stuck after a lid close without a password; `systemctl stop` (and `jarvis-ctl pause --stop`) left jobs running; background jobs ran throttled and couldn't find `claude` outside Homebrew (the installer now remembers your Terminal's PATH; the doctor checks it); copied text lost its accents (no locale); launchd refusing a job said "enabled"; the kit's `say` swallowed macOS's `say -v …`; terminals failed for fish users.
  - `docs/FIRST-10-MINUTES-MAC.md` (day one on a Mac; `jarvis tips` opens it), pictures in `docs/MAC.md`, and tests that are as strict as Hammerspoon where it bites (`tests/mac.sh`: 165 checks, with 202 on the Lua and 37 on the two pages inside them; `tests/mac/hs_api_check.py` checks every Hammerspoon name the Lua uses against its source). Still not run on a real Mac: the checklist in `docs/MAC.md` is that test.
  - **A second pass, walking through a first install as someone who never opens Terminal** (48 things found, all fixed):
    - **Installing**: the Jarvis window now opens when the installer has finished, not in the middle of it over its last question; `install-mac.sh` no longer stops when Claude Code is missing (the window has an Install… button); Sign In opens Claude's own browser sign-in with nothing to type (`claude auth login`), and a download that failed is no longer reported as "installed". The guide says to open Terminal, what Homebrew and `gh auth login` will ask, that macOS may ask whether to open Hammerspoon, and where the switches are on macOS 13, 14 and 15.
    - **Set-up window**: it says "Nearly there" (not "Jarvis is ready") until Claude is signed in and speech to text is downloaded, and the blue button is always the next thing to do; ticks arrive when you come back from the browser or Terminal; it remembers what macOS has already been asked, so the button goes straight to System Settings instead of doing nothing; it closes Hammerspoon's own Preferences window when it opens; it no longer comes back at every login until you click Done; Done stays in view on a 13-inch screen; **What to Say First** opens the day-one page.
    - **Talking**: a quick tap of the talk keys no longer leaves the microphone recording; without the speech model the island says so and brings up the window with the Download button (it used to say "Didn't catch that."); in focus time or during a call, when nothing is spoken, the answer now shows in the island (it stayed on your own words).
    - **Voice shortcuts**: "dark mode" and "light mode" set the mode (they toggled, so "dark mode" in dark mode turned the Mac light); "turn the sound off" / "on" mute and unmute the Mac. `~/.config/voice-command/fast.tsv` is yours once installed, so an existing install keeps its old lines: copy the new ones from `modules/mac/home/.config/voice-command/fast.tsv` if you want them.
    - **Privacy key**: it no longer switches the camera back on after you turned hand gestures off in the menu.
    - **The Jarvis menu**: **Your First 10 Minutes** (the day-one page, no Terminal needed); Check Jarvis and Edit Settings without dots (they ask nothing more); "Open Jarvis" when the Jarvis Chat app isn't built; a key that couldn't be set is listed with the reason as a sentence on its own row; the wake word is marked Experimental, and switching it or hand gestures on without their download says what to run.
    - **Reading window**: the guide's pictures show (they were broken there) and links to other kit files are plain words.
    - **Notifications and Needs you**: no emoji in front of titles that come from the shared scripts; buttons read Open Session and Read Report; routine and focus messages name no Linux commands.
    - **Jarvis Chat on a Mac**: Controls says Island and rings, marks the wake word and gestures as experimental and drops the Animation buttons that did nothing there; Commands shows Mac examples; Return, not Enter; "Continue in the terminal" opens the terminal app the rest of Jarvis uses; the Portuguese texts are complete (its own 46 tests pass). On Linux the app reads exactly as before.
    - **Also**: the speech model is primed with Jarvis, Claude, Hammerspoon on a Mac (new installs; was Omarchy, Hyprland, Superwhisper); usage tips are asked for in a Mac's words there (the Linux prompt is byte-identical); when launchd refuses one job the others named with it are still set up, and the installer says which job waits for the next login.
- **`jarvis-locked`** (core): "is the screen locked?" as one small command (hyprlock on Omarchy), used by `brief-watch`, `jarvis-return`, `jarvis-eod` and `jarvis-personal` instead of each looking for hyprlock. No change in behaviour on Omarchy.
- **Every Jarvis pushes its changes back to the kit** (core, `~/.config/jarvis/kit-rules.md`): the install/update adds one import line to `~/.claude/CLAUDE.md` (once, backup first, rest of the file untouched), so each person's Jarvis knows to port anything Jarvis-related it builds (scripts, panel views, apps such as Crew) into the jarvis-kit clone, scrub and test it, and push the same day, including older local changes an update reported as "kept your version". The "update waiting" notice now says to ask Jarvis to push local changes instead of undoing them.
- **Weekends off for background agents** (`WEEKDAYS_ONLY` in `jarvis-agent run` and `jarvis-autopilot`): no product-agent runs on Saturday or Sunday unless asked (`JARVIS_WEEKEND=1`).

### Fixed
- `jarvis-afternoon`: `paste -sd ';'` now names its input (`-`), which BSD `paste` needs; the same on Linux.
- `jarvis-kit uninstall` exits 0 when it succeeds (it returned 1 on machines without `~/jarvis-data`).
- **Gestures / wake word "off" survives a restart** (`jarvis-ctl set gestures|wake off` now disables the unit too; before, they came back on at every login while the panel showed them off). The battery saver no longer restarts gestures on charge if they were switched off.

### Added (earlier)
- **No more "Do you trust this folder?"** (`jarvis-trust`, core): Claude Code has no setting to pre-trust folders, so Jarvis marks them itself in `~/.claude.json` (`projects["<folder>"].hasTrustDialogAccepted`, only that key, merged under a lock, temp file + rename, backup in `~/.local/state/jarvis/claude-json-backups`, nothing printed). It runs before every agent/session launch (`jarvis-agent open`, `jarvis-session`, `jarvis`, and `jarvis-claude` for the folder plus each `--add-dir`), on `jarvis-trust.path` (a new folder in `~/Work` is trusted within seconds) and `jarvis-trust.timer` (login + every 30 min). It covers `JARVIS_WORK_DIR` (3 levels; each git repo at its root), `~/.local/share/jarvis` and its agents, every agent repo, and extra `JARVIS_TRUST_ROOTS`. `jarvis-trust --check` lists what isn't trusted. Existing installs get the units on the next update. Tests in `tests/run.sh` (2d).
- **`jarvis-parity-daily`** (work, optional timer, daily 07:30): keeps sibling products (the same product in several countries) in step. It reads the source repo's merged PRs and their `Siblings: port` / `Siblings: <XX>-only — reason` footer, marks ports done when a sibling PR says `Port of <tag> #n`, keeps a `features.yml` registry (has / port-needed / n-a per country), opens one Hub task per overdue port and posts a drift report to a Hub channel. Read-only on the repos (git fetch, gh), no AI. Config: `~/.config/jarvis/parity.json`; `--dry` prints instead.
- **Kit updates bring new desktop app versions.** `jarvis-kit update` (and its twice-daily timer) now rebuilds Jarvis Chat, the Alt+Tab switcher and swipes when you have them installed (`pacman -Q`) and the pull brings a newer version or changed sources; before, a new Jarvis Chat only arrived with `./install.sh --build-apps`. The build runs without sudo; the package installs with `sudo -n` if sudo needs no password, otherwise it waits and you get an "Update ready" notification. New `jarvis-kit apps` (also `jarvis apps`) installs what's waiting, asking your password once. `jarvis-kit doctor` has a Desktop apps section ("Update ready: Jarvis Chat 0.4.0 (you have 0.3.0)", or "close it and open it again" when an open app is running an old copy), and the update report lists what happened. An open app is never stopped, and an app newer than the kit's (built from its own repo) is never downgraded. Tests with fake pacman/makepkg/sudo in `tests/run.sh` (6b).
- **Personal features** (self module, `jarvis-personal`, `docs/PERSONAL.md`). Each one is off until you add its word to `JARVIS_PERSONAL` in `~/.config/jarvis/personal/settings.env` (the kit never ships personal data): `dates` (reminders from `dates.tsv` in the morning brief 7 days and 1 day before and on the day, with ages; a missed brief doesn't lose one), `review` (a short "Your week" in Sunday's brief: goals from `goals.md`, learning minutes, computer hours, personal-project commits, what you told Jarvis, the next 14 days), `learner` (a child's minutes yesterday vs a daily target, days on target and streak, from any command that prints `YYYY-MM-DD minutes`), `winddown` (one quiet evening line at the times you set: running jobs and the night-shift queue) and `interview` (once a day after a set time, 1–3 short questions on a rotating topic, asked aloud; the next thing you say is the answer; "skip" passes one, "not now" stops for the day; answers are appended to your profile and never asked again). `context.md` gives voice Jarvis a short personal context, so "when is my daughter's birthday?" just works. Questions come from `claude -p` on your subscription; nothing else calls a model. `jarvis-personal.timer` (every 5 min) does nothing until a feature is on.

### Changed
- **Jarvis Chat has Connections and a Guide** (v0.4.0). Connections shows whether Claude, Gmail, Google Calendar, GitHub, Vercel (CLI and connector), Supabase, the Hub and Discord alerts work, with a one-click fix each through the tool's own browser sign-in (`gh auth login --web`, `vercel login`, claude.ai's Connectors page) and checks that never block the window (`claude mcp list`, `gh auth status`, `vercel whoami`). The Hub takes its MCP address, a token (kept in `secrets.env`, mode 600, and Claude Code's config; never shown again) and your work email. Power users add and remove their own MCP servers (`claude mcp add/remove`, user or folder scope). Guide is a short how-to in English and Portuguese: the views, things to ask, agents and the terminal, connections, voice, privacy, shortcuts.
- **Jarvis Chat has the panel's views** (v0.3.0). A rail on the left: Chat, Today (status, Focus 25/60 min, Where was I?, Look, the morning brief or day wrap), Work (PRs to review, backlog **Start**), Agents (open any agent's terminal session, background jobs and their reports), Night (the night list, add to it, the latest night report), Usage (asks, tokens, cost, Jarvis did, Used for, Tips, By feature), Commands (your slash commands and skills plus things to ask, as one-click prompts) and Controls (voice, wake word, gestures, battery saver, theme mode, animation, nudges). They run the same commands and read the same files as the bar panel (`jarvis-ctl`, `jarvis-backlog`, `jarvis-stats`/`jarvis-insights`, `jtask`, `agents.json`, the jobs and briefs folders), so both always agree; without the kit only Chat and Commands show. A terminal button resumes the chat's session in a terminal, and a step Claude needed approval for ends with **Continue in the terminal**.
- **The Jarvis mute key is `SUPER + .`** (stops it talking at once; free on stock Omarchy, whose emoji picker is `SUPER + CTRL + E`). Mute on/off moved from `SUPER + SHIFT + M` (Omarchy's Music key, so the installer usually skipped it) to `SUPER + SHIFT + H` (H for hush); saying "mute" / "talk to me" still works. Docs, the panel and `jarvis-kit doctor` (new check that `SUPER + .` is bound) say so.
- **Discord DM alerts are off for new installs** (`jarvis-discord.service` is now an optional unit of the work module: `--with jarvis-discord.service`, or answer yes in `--custom`). Existing installs keep theirs.
- **START-HERE starts with installing Omarchy** (step 0), then jarvis-kit; the Mac guide is a side note for people coming from macOS.
- **Easier first install** (usability audit, `docs/USABILITY-AUDIT-2026-11-24.md`). New `docs/START-HERE.md` (seven steps, each with what you should see; `gh auth login` + `gh repo clone` instead of SSH) and `docs/FIRST-10-MINUTES.md` (what to type on day one, partner/sales and developer lists). Interactive `./install.sh` now asks two questions (name, one line about you) and installs the recommended setup; `--custom` asks everything as before. It offers missing packages as one `omarchy pkg add`, downloads the voice, offers to build Jarvis Chat/switcher/swipes, and ends with the doctor's fix list and plain next steps (only on interactive installs into your own HOME; `--no-setup-voice` skips the voice). `jarvis-kit doctor` gives every failure a plain fix, ends with a numbered "to fix, in this order" list (`--summary` prints only that), checks Omarchy, the Claude Code and GitHub logins and crashed units, and treats passwordless sudo as an optional note with the real sudoers line. New `jarvis` command (core): opens Jarvis Chat, `jarvis "text"` is the quick box, plus `tips`, `start`, `doctor`, `update`, `pause`/`resume`.
- **Morning brief reads the email.** The work brief now runs a separate, focused email pass first (`prompt-email.txt`, Opus) that opens every unread non-marketing email (Gmail `get_thread`, plain text) and says what each one actually says and asks of you, instead of guessing from the subject; reports get their numbers and every distinct error cause; marketing is one "skipped" line. "Where we are" uses two unmistakable labels: **Open PRs waiting for you** and **Merged since yesterday (already done)**. `morning-brief --dry-run [FILE]` builds a brief without notifications, voice or new tasks.
- **Deploy staleness from the real commit.** New `jarvis-deploy-status` (work): for each server in `~/.config/jarvis/deploy-targets` (`Name|user@host|/remote/checkout|/local/checkout|branch|ssh-key`) it compares the commit checked out on the server (SSH, read-only) with `origin/<branch>` and prints one plain line ("up to date with main", or "behind main by N changes. Needs a deploy"). The morning brief and `jarvis-report-fixer` use it as the truth about deploys instead of CI runs or agent notes.
- **No more git worktrees** (22 Nov 2026: they kept filling the disk). `jarvis-agent`, `jarvis-do`, `jarvis-report-fixer`, `jarvis-server` (agent runs, scripts, automerge checks) and `jarvis-release` now work in the repo's own checkout: they take a per-checkout lock (`.git/jarvis-checkout.lock`, so two jobs never share it), set aside its branch and uncommitted work (a uniquely tagged stash), switch to a fresh branch from `origin/<base>`, and afterwards switch back, restore the stash and delete `.next`. Work a job leaves uncommitted is stashed as `<tag>-leftover`. Server agents write PR descriptions to `agents/<name>/pr/<name>-<short>.pr.md`, and the server's Claude settings deny `git worktree add` and `git clone`. `jarvis-watch` still removes leftover clean, pushed worktrees and now warns about the rest; nothing creates them.

### Added
- **`jarvis-release`** (work, opt-in, Vercel owner only): every 3 minutes, on the owner's laptop and as the owner's `gh` login, merges team "Dev → main" PRs (or PRs labelled `release`) into each repo's production branch with `gh pr merge --merge`. A merge commit is authored by whoever merges, so Vercel builds it instead of Blocking it. Merges only non-draft, MERGEABLE PRs by repo collaborators without a `hold`/`do-not-merge`/`wip` label (plus an optional local check), then watches the Vercel production deploy and reports Ready, or Error/Blocked with a notification and a PR comment. Never squashes, rebases, pushes or reverts. Off until `jarvis-release enable`; `status`, `run --dry-run`, `log`, `pause`. Repos in `~/.config/jarvis/release.json`. `docs/DEPLOYS.md` makes it the primary path (deploy hooks + the Action become fallbacks; Actions is broken on billing) and adds "Rules for everyone". Agents now open "Dev → main" PRs to release. Tests in `tests/release.sh`.
- **`jarvis-deploy`** (work) and **`docs/DEPLOYS.md`**: production deploys on Vercel that the "commit author has no deploying seat" rule doesn't block. The owner runs `jarvis-deploy setup <projects>` once: a deploy hook per project, stored as a GitHub secret, and a main-only Action that POSTs it on merge. `jarvis-deploy deploy <project>` is the token fallback (fresh checkout, no Git metadata, token via `VERCEL_TOKEN`). Tests in `tests/deploy.sh`.
- **Jarvis Chat** (desktop, built with `--build-apps`): a friendly chat window over Claude Code for teammates who'd rather not use a terminal. Past chats in a sidebar (each resumes its own session), Markdown replies streamed live, tool calls as plain-words status lines you can expand, Stop/Esc, paste or drop files, Superwhisper dictation, read aloud with `say`, the working folder in the header, and the live Omarchy theme and language. Sources in `modules/desktop/apps/jarvis-chat` (also github.com/Revenue-Precision/jarvis-chat).
- **Jarvis speaks first.** `jarvis-tell` (core): one deduped line (notification, island, optional voice) so Jarvis tells you before you ask; history in `~/.local/state/jarvis/told.tsv`. Autopilot/watcher agent runs now end with one quiet line instead of silence.
- **`jarvis-watch`** (work, optional timer, every 10 min): PR conflicts on agent branches go back to the owning agent; merges are announced, the backlog synced, after-merge steps handed to the agent, and pricing/funnel merges get metric re-checks 2 and 7 days later; a 2-hourly roll-up while agents run; a disk guardian (85%: safe cache cleanup + a spoken line); leftover pushed worktrees removed. Repos come from `backlog.json` (`repos`, optional `watchRepos`).
- **`jarvis-pr-review`** (work): a comment-only pre-review of each new agent PR (never approves, merges or pushes).
- **`jarvis-metrics-review`** (work, optional timer, Monday 08:00): an SEO + conversion review per product from `~/.config/jarvis/metrics-review.json`.
- **`jarvis-autonomy-report`** (self, Monday 08:30): the weekly "what you ask and what Jarvis should start on its own" report, kept as a history in `<briefs>/jarvis/` with a trend vs last week.
- **`jarvis-clip-hook`** (core, opt-in Claude Code hook): a new screenshot or text on the clipboard rides along with your next prompt (short single tokens, likely passwords, are never forwarded; headless `claude -p` runs are skipped).
- Instant "music on" / "put some music on" voice shortcut.
- **`docs/GETTING-STARTED.md`**: a one-page tutorial for new users (quick box vs the Jarvis terminal, agents, doctor/take, voice, where edits go, what to do when stuck).
- `jarvis-session send "text"` (agents): hands a message to the main Jarvis terminal (types it in when the terminal is open and `wtype` is installed; otherwise opens it and copies the text).

### Changed
- **The quick box no longer dead-ends on real work.** The panel box and the SUPER+ALT+J prompt now say they're for quick commands. When a typed or push-to-talk request isn't a command ("I didn't catch a command"), `voice-command` hands it to the Jarvis terminal session instead (wake-word chatter doesn't). Commands, instant shortcuts and `jarvis-do` jobs work as before.
- **Morning brief = "where are we".** It now lists agent runs from the last 24 h, open agent PRs, and what Jarvis already said; on Mondays the week ahead; and it opens itself after it's written.
- Morning brief passes its prompt on stdin (a large backlog went past the 128 KB argument limit and the brief failed silently).

## [0.2.2] - 2026-11-13

### Added
- **Automatic updates.** `jarvis-kit update` pulls the latest kit from GitHub and applies it. Kit files you've edited are kept (it checks them against checksums taken at install) and listed in the report. `jarvis-kit-update.timer` runs it at 09:00 and 14:00 and is on by default. `--check` shows what's new without applying it.
- **Friday week in review.** On Fridays the 18:00 wrap covers Monday to Friday: earlier day wraps, PRs merged and open per agent repo, jobs, commits, tasks and the open backlog, written up with a stronger model.

## [0.2.1] - 2026-11-13

### Added
- **`docs/start-here-mac.md`**: the guide for new users coming from macOS. It covers OS-level control and the safety switches, a Mac → Omarchy cheat sheet, where every setting lives, the live background, alerts and notifications, and running agents.
- **Live background on by default** (laptops): the installer asks, defaulting to yes, and runs `jarvis-theme on`. `--no-live-background` skips it.
- `jarvis-said`: click the HUD island or captions to read what Jarvis said; right-click to stop it talking.
- `mdview`: a Markdown reading window with tables and task lists that re-renders on save (optional deps `cmark-gfm`, `chromium`).

### Removed
- **profile-alex** and `docs/live-fixes.md` are out of the repo: personal presets now live in a private folder passed with `--profile <path>`. Fresh installs start from empty templates.

### Changed
- `persona.md` template: a short base plus empty **Personality / About me / Rules** sections to fill in. Alex's butler style is no longer the default.
- `jarvis-report-fixer`: skips the run (no Claude call) when another machine already pushed today's `jarvis/<id>-<date>-*` branch. `--force` overrides this.
- HUD: the island window is only the pill. Its chips are clickable: agents open the job list, the meeting chip opens the calendar.
- `jarvis-hud` keeps the last 200 spoken lines in `~/.local/state/jarvis/said.tsv`.
- Agent browser clean-up now applies to every user service, including ad-hoc `systemd-run` jobs (`service.d/jarvis-browser-cleanup.conf`). It only matches automation Chromium (`--remote-debugging-*`), never your own browser.

## [0.2.0] - 2026-11-11

The **server** profile: Jarvis headless on a team server, working on its own.

### Added
- **`--profile server` / module `server`** for Ubuntu 24.04 LTS: no Omarchy, Hyprland, Wayland or voice. Installs on its
  own and reuses the headless scripts of core/agents/work (new `BORROW` list in `module.conf`). Writes
  `~/.config/jarvis/secrets.env` (mode 600) from an example, and keeps all memory and state in one data dir
  (`~/jarvis-data`, with `~/.local/share/jarvis` and `~/.local/state/jarvis` linked into it).
- **`jarvis-server`**: per-product passes run by user timers (Europe/Lisbon): `errors` hourly (new Vercel runtime
  errors → reproduce → fix branch; skips without a Claude call when nothing is new), `seo` nightly (Search Console via a
  service account + live robots/sitemap), `codecheck` nightly (typecheck/lint/tests/build, audits, Dependabot),
  `report` at 07:00 (per product: shipped, errors, SEO movement, open PRs and who they wait on; JSON + Markdown for the
  Hub) and `queue` (runs the tasks the report planned, with the report's feedback fed into the agent's next prompts).
  Optional, off by default: `spare` (offers in the Hub via its MCP, acts only on accepted items), `issues` (GitHub issues
  labelled `jarvis`, result commented back), `automerge` (rules in `automerge.json`, all off; never `main`; hook for a
  future reviewer agent). Also `check`, `repos sync`, `seed`, `task`, `publish`, `proposals`, `fetch`, `backup`.
- Agents commit on `jarvis/<agent>-*` branches but can't push (no GitHub credentials in their environment, plus a
  pre-push hook); Jarvis pushes those branches and opens PRs only into `dev` (`JARVIS_PR_ALLOWED_BASES`). Production
  data is read-only for agents (a read-only Postgres role); data changes become proposals for a human.
- **`jarvis-status`** (text, `--json`, `--write` → `status.json`, `serve` → a read-only page on 127.0.0.1) and
  **`jarvis-display`** (optional Xvfb + view-only VNC + noVNC, so a human can watch the agents' real Chromium).
- **`jarvis-notify`** (core): the one way any script tells a human something. Sinks: `desktop` (unchanged laptop
  behaviour), `file`, `dryrun`, `none`. `install.sh --notifier`.
- `docs/server-setup.md` (the weekend checklist) and `docs/hub-format.md` (formats and the Hub MCP contract);
  `tests/server.sh` (server profile in a throwaway HOME with fake `claude`/`gh` and a local git remote).

### Changed
- `jarvis-claude` is now the guard every Claude call passes: refuses while paused (`jarvis-ctl pause|resume|paused`),
  detects usage/rate-limit answers and pauses until the reset time, and limits concurrent runs when
  `JARVIS_MAX_AGENTS` is set (the server uses 3; laptops are unchanged). Exit 75 = skipped.
- `jarvis-agent`, `jarvis-do`, `jarvis-report-fixer` notify through `jarvis-notify`; `jarvis-agent` has a headless mode
  (server rules, Claude deny-rules file, headless or display browser, `JARVIS_RESULT_FILE`, waits for its agent lock).
- `jarvis-log` also writes `audit.jsonl`, with key-shaped strings redacted.
- `jarvis-jobs open` prints the report when there's no desktop.

## [0.1.0] - 2026-11-11

First packaging of Alex's Jarvis setup as jarvis-kit.

### Added
- Modules **core**, **agents**, **work**, **desktop**, **self** (opt-in), and the **profile-alex** preset.
- `install.sh`: dependency check, questions (name, voice, modules, work settings, optional units), writes
  `~/.config/jarvis/kit.env`, copies files and fills templates, keeps your existing config, backs up whatever it
  replaces, checks the Jarvis keys against your current binds and writes them to their own included
  `~/.config/hypr/jarvis-kit.lua`, enables the HUD/panel plugins, installs and enables user units. Has `--dry-run`, plus
  `--no-systemd`, `--no-hypr`, `--no-plugins` and `--yes`. A HOME that isn't your login home is never allowed to touch
  the live session.
- `jarvis-kit uninstall` (removes and restores from the manifest), `doctor`, `render`, `setup-voice`, `setup-wake`,
  `setup-gestures`, `status`.
- `tests/scrub.sh` (secrets and personal-data check) and `tests/run.sh` (dry run and throwaway-HOME installs).

### Changed (compared with Alex's live scripts)
- Personal values (name, voice name, paths, company, people, repos, GitHub org, Vercel team, Supabase project,
  Discord names, Chrome app ids) now come from `kit.env` or a config file instead of being hard-coded; `/home/<user>`
  paths are `$HOME`.
- **Reader** (`jarvis-brief`): the brief/day-wrap window is titled "Morning brief · DATE" / "Day wrap · DATE" (agent
  reports "Jarvis · NAME") and opens on the workspace you're on, focused. It used to be titled "Omarchy" and could
  appear on another workspace.
- `morning-brief`: without the work module it's a local brief (tasks, yesterday's work, night shift) with no tools.
  The Gmail/Calendar version is `prompt-work.txt` in the work module.
- `voice-command`: fixed an apostrophe in the instruction prompt that made bash drop the whole prompt (see
  `docs/live-fixes.md`); also reads `shortcuts.d/*.md`, so modules can add shortcuts.
- `jarvis-emily-fixer` became `jarvis-report-fixer`, configured by `JARVIS_FIXER_*`.
- `jarvis-backlog` reads section → agent/repo from `~/.config/jarvis/backlog.json`.
- The bar panel's Sessions row is built from `agents.json`. The HUD/panel plugin ids are `jarviskit.hud` / `jarviskit.panel`.
- `jarvis-ctl`'s battery check finds any mains adapter, instead of only `ACAD`.
- `jtask`: tasks that aren't Claude's belong to you, whatever owner name older lists stored.

### Not included
- `jarvis-regen-agueda` (a one-off with a customer address), the flavour-sync and voice-corpus units (they depend on
  `~/Work/omarchy-flavour` and `~/Work/voice`), and anything under `~/.local/share/jarvis`, `~/Work/voice`, Claude
  memory/projects, `.env` files or keys.
