# Changelog

## [Unreleased] - 2026-11-16

### Added
- **Agent loop hardening and a dress rehearsal** (`jarvis-loop`, `jarvis-loop-check`, `jarvis-human`, `jarvis-agent`; reviewed with a Gemini second opinion).
  - **`jarvis-loop rehearse`:** plays the next 10 weekdays over a copy of the lane's real cards (Hub, else `jarvis-backlog export --json`) with the real dispatcher and a person playing gate B at 09:00 and 15:00. It reports where each card ended, cycle times, where the waiting was, and what fell to the person.
  - **Simpler config:** `jarvis-loop config` shows every default filled in and names typos. Only `lane`, `me` and `products` are needed: a product's agent, repo and base come from `agents.json` and its checkout.
  - **Safer reviews and checks:**
    - the reviewer runs with no tools and no MCP servers, and the card, PR and diff are treated as data;
    - quotes are checked against the diff, including deleted files;
    - a check reruns only on new commits and waits up to 30 minutes for a building preview;
    - the preview bypass header goes only to Vercel or configured hosts;
    - the Stop hook takes the checks from the base branch, so a run can't weaken them.
  - **Crash safety:** builds are recorded with their process start time before the card moves, and a timeout stops the whole process group. A corrupt `state.json` is set aside. Writes are atomic, and orphaned builds are stopped.
  - **People:**
    - a closed PR sends the card back to Idea;
    - a PR that can't be read for an hour goes to a person;
    - a card stuck past `stuck_days` gets one nudge;
    - hours may wrap past midnight;
    - outside hours, PRs are still followed.
  - **Statuses:** `status --json` adds recent steps and each card's why, since, who it's waiting on and its preview.
  - **For you:** shows the reviewer's verdict, flags and preview on review items. It never moves a loop card on the Hub, a new commit brings Review and merge back, and an answered question doesn't come back as a loose step.
  - **Simulate:** covers "not now", builds with no PR and a closed PR.
  - **The fake Hub** refuses a second card in progress per product, as rp-builder 0158 now does.
- **Jarvis Chat 0.14.0 in the kit** (desktop, synced from 0.5.0). A calmer look (Inter, design tokens, compact density). A HUD, a timeline with an inspector, notifications and a command palette as the hub. A start screen that catches you up, and run actions with a grouped recap. Antigravity usage beside Claude's. **For you** lists the steps only you can do (`jarvis-human`), with today's question from `jarvis-personal`. The **agent loop** card shows the lane's state, budget, cards and what it did lately, and turns amber when the lane stops running or can't read the Hub. In the list, **Unblock** takes your answer for the next build, and **Review and merge** shows the reviewer's verdict, flags and preview.
- **Agent loop MVP** (`jarvis-loop`, work module; [docs/agent-loop.md](docs/agent-loop.md), Mac mini setup in [docs/loop-mac-mini.md](docs/loop-mac-mini.md)). **Guard** before any model sees a diff: a key-shaped added line blocks with file and line (the value is never repeated); large changes and protected paths (migrations, `.env`, payments, auth, CI…) are flags on the review card; a new SQL migration becomes a **DB step** for the reviewer unless `db_writes` is on. **Budgets** per lane (`budget`: builds/reviews per day, builds at once), a wall clock per build (`build_timeout_min`, the build's process group is stopped), size L cards are blocked and handed to the owner to split. **"Not now" is never an attempt**: busy agent, Jarvis or lane paused, or Claude's usage limit leaves the card waiting. **On hold**: an agent that stops on a question puts the card on hold for the reviewer (blocked, `qa.human`), it shows in **For you**, and the answer is handed to the next build. Hub calls retry, and a Hub that's unreadable for 3 passes notifies once (and on recovery). New commands: `log` (one line per step, `events.jsonl`), `status --json`/`--cached` (+ `status.json` for Jarvis Chat), `pause`/`resume`, `doctor` (read-only: tools, Claude logged in as the lane's person, gh, the kit jarvis-agent, checkouts, the Hub's loop tools), and `simulate` (the real dispatcher against a fake Hub, `gh`, agent, reviewer and preview, playing the person; covers block → rebuild, a question answered, a secret, a migration, an L card and a dated card). The Gemini second opinion inlines the diff (cut to 100 kB). Team lanes `alex`/`sam` in `profiles/server/.../loop-lanes/` (off). Tests in `tests/loop.sh`.
- **For you shows loop cards** (`jarvis-human`): a blocked card is "Unblock T26-5: …" with its questions, and `done hub:T26-5 "answer"` (or ticking it in Jarvis Chat) unblocks it on the Hub and stores the answer; a card in PR review is "Review and merge: …" with the PR. Cards the loop is working on stay hidden. Non-blocking steps (DB steps) are copied into your own list once. Tests in `tests/human.sh`.
- **Agent loop, phase 1** (`jarvis-loop`, work module, opt-in `jarvis-loop.timer` or `jarvis-loop launchd --install` on macOS; [docs/agent-loop.md](docs/agent-loop.md)). A dispatcher with no AI for one person's lane. It reads Hub cards for the lane's products and claims an Approved one, then runs the product's agent (Opus, `--max-turns`, Claude's JSON answer kept). A Stop hook (`jarvis-loop-check`) runs the repo's typecheck, lint and tests, so the agent can't finish while they fail. Next it checks the PR: a read-only `claude -p` reviewer blocks only on evidence found in the diff (an optional Gemini second opinion through `agy`), and the Vercel preview gets a smoke test. A passing card is assigned to the reviewer with one review comment. A failing card goes back with its blockers, at most twice. Merged and released PRs move the card on. Human steps in agent reports are posted on the card through jarvis-human's parser. `jarvis-backlog export --hub` puts backlog items on the board once (deduplicated by `source_key`). `jarvis-agent` gains `JARVIS_MAX_TURNS`, `JARVIS_AGENT_SETTINGS` and may call `agy -p`; `jarvis-claude` gains `JARVIS_CLAUDE_JSON`. Needs the Hub's agent-loop fields and `claim_task`. Tests in `tests/loop.sh`.
- **"For you": the steps only you can do, in one list** (`jarvis-human`, core). It collects the items agents leave for you in their reports, under headings such as "For <you>", "For you", "For <you> and <someone>", "Decisions", "DB steps" and "Manual steps". In a section for several people, "Name: …" items go to that person, and "still open from before" repeats are skipped. It also shows your open Hub tasks (Sprint, In progress, Review; read-only, cached five minutes) and your own steps, in the same `tasks.json` as `jtask`. `add`, `done`, `undo`, `snooze`, `unsnooze` and `count`. Done on a Hub task moves it to Done on the Hub as you. Each report step has a stable id, so done stays done and a deleted step never comes back. The first scan looks back 7 days. Jarvis Chat shows the list as **For you**. Settings: `JARVIS_HUB_EMAIL`, `JARVIS_HUB_SERVER`, `JARVIS_HUMAN_LOOKBACK_DAYS`. Tests in `tests/human.sh`.
- **Ops watchdog** (`jarvis-watchdog`, work + server, opt-in timers `jarvis-watchdog.timer` weekday mornings 09:30 and `jarvis-watchdog-critical.timer` hourly 08:05–21:05 for checks marked critical). No AI, read-only: sites answer 200, `/status` payment flags, a cron server's daily job logs over ssh (last line from today and not FAILED), the latest GitHub/Vercel production deploy is Ready, and a local model is on the GPU (skipped when not reachable). A failure opens **one** high-priority Hub task for the check's owner (deduplicated by a `watchdog-key:` line) and sends one notification; on recovery it notes it on the task, moves it to done and tells you. Output masks keys and `name=value` text. Config `~/.config/jarvis/watchdog.json` (none → does nothing; the team's checks are in `profiles/server`). `--dry` checks only, `status` shows what's failing. Tests in `tests/loop.sh`.
- **Model switcher in Jarvis Chat** (desktop, Jarvis Chat 0.5.0): a small pill beside the microphone picks the model (Default, Opus 5.5, Sonnet 5.5, Haiku 5.5, Fable 5.2) and effort (Default, low to max), passed to `claude -p` as `--model`/`--effort`. Each chat remembers its pick and a new chat starts with the last one. Default passes nothing, so Claude Code's own setting still applies for anyone who never touches it. When the `agy` CLI is installed, **Gemini 4 Neon** is offered too (`agy --model gemini-4-neon-<effort> --output-format stream-json`), with its own conversation kept beside Claude's.
- **Antigravity button in the bar panel** (core, opt-in, off by default): set `JARVIS_PANEL_ANTIGRAVITY=1` in kit.env and, when the `agy` CLI is on PATH, the panel shows an Antigravity button that opens it in a terminal or focuses the one already open (`omarchy-launch-or-focus-tui agy`). `jarvis-ctl status` reports it as `antigravity`. Nothing changes for anyone who leaves it off.
- **Every Jarvis pushes its changes back to the kit** (core, `~/.config/jarvis/kit-rules.md`): the install/update adds one import line to `~/.claude/CLAUDE.md` (once, backup first, rest of the file untouched), so each person's Jarvis knows to port anything Jarvis-related it builds (scripts, panel views, apps such as Crew) into the jarvis-kit clone, scrub and test it, and push the same day, including older local changes an update reported as "kept your version". The "update waiting" notice now says to ask Jarvis to push local changes instead of undoing them.
- **Weekends off for background agents** (`WEEKDAYS_ONLY` in `jarvis-agent run` and `jarvis-autopilot`): no product-agent runs on Saturday or Sunday unless asked (`JARVIS_WEEKEND=1`).

### Fixed
- **The daily interview asks even when Jarvis is muted** (`jarvis-personal`, self): muting had silently stopped it; it now asks as a notification instead of by voice.
- **`jarvis-agent seed` works on macOS** (`uuidgen` when there's no `/proc`).
- **Autopilot shares the day across products and respects dates.** Each tick serves the agents with the fewest runs today first, and `maxPerAgentPerDay` (default 3) caps any one product, so one product can no longer take every run. Items that say "re-check ~10 Dec", "compare about 10 Dec", "not before Wed 18 Nov" or "on Mon 30 Nov" wait for that date, and "re-check …" / "a week after #N is live" with no date waits for a person (`jarvis-backlog list` shows ⏸ and why; the panel's one-click Start still works). `backlog.json` may name you (`"me"`) when there's no kit.env.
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
