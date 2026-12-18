# The agent loop (`jarvis-loop`)

The agent loop turns approved cards on the Hub board into reviewed pull requests, one lane per person.
- **The dispatcher:** `jarvis-loop` is a script with no AI. Every 10 minutes it reads the board, claims a card and starts the product's agent. It then checks what the agent produced (guard, reviewer, preview) and moves the card on.
- **People decide at three points:** which cards to approve (gate A), which PRs to merge (gate B), and what to release (gate C, Fil's `jarvis-release`).
- **Everything else needing a person** shows in their **For you** list: `jarvis-human`, and Jarvis Chat's For you view.

**Who works on what:** each person's own Jarvis, on their own computer, works the cards assigned to that person. The team's Jarvis account (its own email and its own machine, the Mac mini; "the box" by any other name is that same machine) works the cards assigned to Jarvis.

**Revenue Precision's lanes** run on a shared Mac mini, one macOS user per person.
- Each user is signed in to that person's own Claude subscription, with Opus as the main model.
- Alex's lane builds Fil's products, and Alex reviews them. Sam's lane builds Amparo, Citius Express and Contratos na Hora.
- Setup is in **[loop-mac-mini.md](loop-mac-mini.md)**.

## What happens to a card

| Stage | Who acts | What happens |
|---|---|---|
| Idea, Bet | people | Cards come from `jarvis-backlog export --hub`, the SEO bot or people. Moving one to **Approved** is gate A. A size **L** card is never built: the loop blocks it and asks the owner to split it. |
| Approved → **Building** | `jarvis-loop` | Claims the card (`claim_task`, `claimed_by = loop:<lane>`) and runs `jarvis-agent run <product> --now`. The run uses Opus with `--max-turns` (80) and JSON output. A **Stop hook** (`jarvis-loop-check`) runs the repo's checks as they are on the base branch (`.jarvis/checks`, else typecheck, lint and tests from `package.json`), so the agent can't finish while they fail and can't weaken them by editing them. The run applies its own additive migrations (backup first, `APPLIED: <file>` in its report), and it's stopped after `build_timeout_min` (150). |
| Building → **Checking** | `jarvis-loop` | Needs a PR into `dev`. If the agent stopped on something only a person can do ("For Alex", "Decisions", "DB steps"), the card is put **on hold** (see below), which doesn't count as a failed attempt. With no PR and no question, the card goes back to Build. |
| Checking | `jarvis-loop` | Four checks run, in this order (details below the table):<br>1. **Guard** (no AI);<br>2. **Reviewer:** a `claude -p` with no tools that blocks only on evidence;<br>3. **Second opinion** (optional): Gemini;<br>4. **Preview:** an HTTP smoke test of the PR's Vercel preview. |
| → **PR review** | the reviewer | When all pass, the card is assigned to the reviewer with one **review comment**: what changed, the metric, the preview, notes, flags, the second opinion, steps for you, and the PR link. It shows in their For you as "Review and merge: …". A failed check sends it back to Build with the blockers, at most `max_attempts` (2) times. After that it's blocked and handed to the reviewer. |
| → Releasing → Done/Measuring | `jarvis-loop` | Merged into `dev` → Releasing. When the merge commit reaches `main`, the card moves to Done, or to Measuring if it names a metric. |

**The Checking steps:**
1. **Guard** (no AI, before any model sees the diff):
   - a key-shaped string added anywhere is a hard blocker, with file and line, and the value is never repeated;
   - more than `guard.max_added_lines` (800) added lines, or changes to protected paths (migrations, `.env`, Stripe, payments, webhooks, auth, CI, `vercel.json`, `middleware.ts`), are flags on the review card;
   - a new SQL migration is Jarvis's: the build applies it, and any it didn't are applied by the loop once the PR merges (`jarvis-db-migrate`: a read-only snapshot of the tables first, then the SQL, then a check). Only destructive SQL (DROP, DELETE, TRUNCATE, RENAME, a type change) becomes a **DB step** for the reviewer. No Supabase token or no known project on the lane's machine shows once, as one item in For you.
2. **Reviewer:** `claude -p --output-format json` (Opus) with **no tools and no MCP servers** (`--tools ""`, `--strict-mcp-config`). The card, the PR, the file list and the diff are inlined, marked as data and not instructions, so a PR can't talk the reviewer into anything or make it run something. It **blocks only on evidence**: a file, line, a quote that's really in the diff (checked), the trigger, and what breaks. Anything else becomes a note. A check runs again only when the PR has new commits.
3. **Second opinion (optional):** Gemini via `agy -p "<rules + card + diff inlined>" --model gemini-4-neon-high`. Headless `agy` can't ask for tool permissions, so everything goes in the prompt, cut to 100 kB because Linux limits one argument to 128 kB. Being an argument, the prompt (rules, card, diff: never a secret, since the guard runs first) is visible in `ps` on that machine while it runs. It's advisory unless `second_review.blocking` is set.
4. **Preview:** an HTTP smoke test of the PR's Vercel preview: the configured paths, expected status, JSON keys and text. While the preview is still building the check waits (up to 30 minutes) instead of failing. Only https URLs on `*.vercel.app`, the template's host or `preview.hosts` are fetched, and the bypass secret goes only to those.

### On hold: when the agent needs a person
An agent writes what only a person can do under "## For <reviewer>" or "## Decisions (for <reviewer>)", with its recommendation. When that happens:
- **The card is put on hold:** it's blocked, assigned to the reviewer, and the steps are stored on the card (`qa.human`).
- **The person sees it** in For you (`jarvis-human`, Jarvis Chat) as "Unblock T26-5: …", with the questions underneath, plus a notification.
- **They answer in one step:** type the answer under the card in Jarvis Chat's For you and press *Answer and unblock*, or run `jarvis-human done hub:T26-5 "Go with Ver plano"`. That unblocks the card on the Hub and stores the answer (`qa.answers`). An answered question doesn't come back as a loose step.
- **The next build is told** what it asked and what the answer was.

Steps that don't block the build, like a destructive DB step to run after the merge, are copied into the person's own list once. They stay there after the card is done.

### Limits and guardrails

| What | Default | Where |
|---|---|---|
| Cards in Building/Checking per product (all lanes) | 1 | built in |
| Cards waiting in PR review per reviewer before new builds stop | 2 | `max_open_reviews_per_reviewer` |
| Builds / reviews per day per lane | 8 / 16 | `budget` |
| Builds at once per lane (one Claude subscription) | 2 | `budget.max_parallel_builds` |
| Turns per build / review | 80 / 25 | `turns` |
| Wall clock per build | 150 min | `build_timeout_min` |
| Attempts before a card is handed to a person | 2 | `max_attempts` |
| Migrations | applied by Jarvis (build, else the loop after the merge) | product `supabase`: project ref per migrations folder |
| Weekdays, hours (`[22, 6]` wraps past midnight) | Mon–Fri, 08–20 | `weekends`, `hours` |
| Days in Checking / PR review / Releasing before one nudge | 1 / 3 / 5 | `stuck_days` |
| Not before a date | the card's `not_before` | Hub |

- **Never an attempt:** "not now" doesn't count against a card. That covers the agent busy with another job, Jarvis paused (`jarvis-ctl pause`), the lane paused (`jarvis-loop pause`), and Claude's usage limit (`jarvis-claude` exit 75). In those cases the card waits; already-merged PRs are still followed to release.
- **Outside hours, weekends, paused:** builds are still collected and PRs followed to release; nothing new starts and no check runs.
- **Hub down:** if the Hub can't be read for 3 passes in a row, the person gets one notification, and another when it's back.
- **GitHub trouble:** a PR that can't be read for 6 passes in a row (about an hour) is flagged to a person once.
- **Stuck cards:** a card that sits in Checking, PR review or Releasing past `stuck_days` gets one nudge to the person it waits on.
- **Crash-safe:** each build is recorded (with its process start time) before the card is staged, so a crash or reboot never leaves a card in Building with nobody watching; a corrupt `state.json` is set aside, you're told, and no build starts that pass.
- **Claims:** a lane only touches cards it has claimed.

## Seeing what it does
- **`jarvis-loop status`** shows:
  - whether the lane is on or paused, and why;
  - today's budget;
  - each product's cards by stage, including blocked cards and those waiting on a person;
  - builds running on this machine.

  `--json` is the same for Jarvis Chat, and `--cached` reads the last pass's `status.json` without calling the Hub.
- **`jarvis-loop log [N] [T26-5]`** is one line per step: claimed, build_started/finished, review_done, sent_back, waiting_on_human, stage, flagged, blocked, error. It comes from `~/.local/state/jarvis/loop/events.jsonl`, which is kept at about 5 MB plus one older file. Each build's report, exit code, Claude JSON and log are in `runs/`.
- **On the card:** a comment at every step (build started/finished, check failed with the blockers, the review card, merged, released). With rp-builder 0159, every stage change is also in the Hub's activity log.
- **For you** (`jarvis-human`, Jarvis Chat) shows only what needs the person: unblock (why, the questions, a field for the answer), review and merge (the reviewer's verdict, flags, preview and PR buttons), and DB steps.
- **Jarvis Chat's loop card** at the top of For you, on the machine that runs the lane (elsewhere, For you still shows the cards that need you, from the Hub): on/paused/off, today's budget, each card's stage in plain words, who it waits on and since when, and what the loop did lately. It turns amber when the lane is on but hasn't run for 30 minutes, or the Hub didn't answer.

## Checking it without touching anything
- **`jarvis-loop simulate`** runs the real dispatcher against a fake world (fake Hub, `gh`, agent and reviewer, and a local preview server) and plays the person between passes. It covers:
  - a reviewer block and rebuild;
  - a question answered in For you;
  - a secret caught by the guard;
  - a migration Jarvis applies after the merge (`db_applied` in the log);
  - an L card;
  - a dated card;
  - "not now" (exit 75), two builds with no PR, and a PR closed without merging.

  Exit 0 means every card ended where it should. `--json` gives the full record, and `--keep` leaves the files. It takes a few seconds.
- **`jarvis-loop rehearse`** is a dress rehearsal over a **copy of the lane's real cards** (from the Hub, else `jarvis-backlog export --json`, or `--cards FILE`). It plays the next 10 weekdays (`--days N`) in pinned time with the real dispatcher, a fake agent, `gh` and reviewer: passes every 30 minutes in hours, the reviewer approves and merges at 09:00 and 15:00, releases go out at 18:00. Cards you'd approve at gate A are approved (agent-sized ones, or all with `--approve-all`). It prints a table per day, where each card ended, cycle times, **where the waiting was** (one card per product at a time, the reviewer's cap, the budget) and what fell to the person, with For you snapshots. Nothing real is written.
- **`jarvis-loop config`** prints the lane's config with every default filled in, and what's wrong or unknown in it. A config problem stops `tick` (exit 1) rather than guessing.
- **`jarvis-loop doctor`** checks this machine for this lane, read-only:
  - the tools;
  - that `claude` is logged in **as the lane's person**;
  - `gh`;
  - the kit `jarvis-agent`;
  - each product's checkout;
  - the Hub's `claim_task`/`add_task_comment` tools and loop fields;
  - the preview bypass secrets.

  It ends "ready" or with a list of fixes.
- **`jarvis-loop tick --dry`** is one real pass against the real Hub that writes and starts nothing.
- `jarvis-loop review T26-5` runs the check step on one card and prints the verdict.

## Setting up a lane
1. **The Hub:** rp-builder migration `0158_agent_loop.sql` (card fields, `products` with owners, `claim_task`), plus the MCP changes (`claim_task`, `add_task_comment`, and the loop fields and filters on the task tools). `0159_agent_loop_stage_history.sql` adds the stage history.
2. **`~/.config/jarvis/loop.json`:** only `enabled`, `lane`, `me` and `products` are needed. A product's agent defaults to its key in `agents.json`, its repo and base to that agent's checkout, its reviewer to `me` and its owner to the reviewer; `jarvis-loop config` shows the result, and `jarvis-loop --help` every setting. The team's lanes are in `profiles/server/home/.config/jarvis/loop-lanes/` (`alex.json`, `sam.json`).
3. **Cards:** run `jarvis-backlog export --hub --product pgou --dry`, then the same without `--dry`. Move the cards to build to **Approved**.
4. **Check it:** `jarvis-loop doctor`, then `jarvis-loop simulate`, `jarvis-loop rehearse`, then `jarvis-loop tick --dry`.
5. **Switch it on:** `jarvis-loop on`, then:
   - macOS: `jarvis-loop launchd --install`;
   - Linux: `systemctl --user enable --now jarvis-loop.timer`.
   - Windows: `jarvis-loop start` (no timer; [below](#on-windows-jarvis-loop-start-and-stop)).

## On Windows: `jarvis-loop start` and `stop`
Windows has no timer for the loop. One background process, the **runner**, does a pass every `every_min` (10) minutes
while you work, until you stop it. Nothing starts it again by itself: no Task Scheduler task, no login item, no watchdog.
- **`jarvis-loop start`** switches the lane on and starts the runner (`--dry`: dry passes that claim, build and write
  nothing, and need no Claude login; `--foreground` keeps it in this terminal).
- **`jarvis-loop stop`** is the one off switch: the lane goes off, the runner ends, and every build it has running is
  stopped with everything it started. Their cards go back to Approved, which isn't an attempt (now if the Hub answers,
  else at the next start). The loop's checkout is left as the build had it; the next build puts it right.
- **The status file** for any program to read: `~/.local/state/jarvis/loop-status.json` (`JARVIS_LOOP_STATUS_FILE`
  moves it). `running`, `pid`, `pid_started`, `lane`, `hub_lane`, `products`, `dry`, `every_min`, `started_at`,
  `stopped_at`, `card` (the card being built, or null), `builds`, `last_tick_at`, `next_tick_at`, `last_result`,
  `stopped_builds`, `claude_config_dir`, `account`, `updated_at`. It's written on start, after every pass, on stop and
  when the runner ends or crashes. `running: true` with a pid that's gone means it was killed (a log-off, a reboot);
  `jarvis-loop running` puts the file right and prints it.

**It keeps to itself.** `start` refuses until all of this holds:
- **Its own Claude home:** `claude_config_dir` in loop.json, a new folder made by `jarvis-loop claude` (never `~/.claude`,
  your home folder, or the Claude home of the terminal that runs it). Every Claude run of the loop uses it
  (`CLAUDE_CONFIG_DIR`), so your own settings, sessions and logins are never touched. Log in there with
  `jarvis-loop claude` and `/login`, with the account the loop should spend; `account` (an email) makes `start` check it.
  Add the Hub there too: `jarvis-loop claude mcp add --scope user --transport http hub <url> --header "Authorization: Bearer rpmcp_…"`.
- **Its own agents and checkouts:** `agents_file` (e.g. `~/.config/jarvis/loop-agents.json`) and, for every product, a
  git worktree of its own under `worktrees` (default `~/.local/share/jarvis/loop/worktrees`):
  `jarvis-loop checkout <product> --from <your checkout>`, then `jarvis-loop agent seed <product>`. A worktree shares
  its repo's `.git` with your checkout, so Jarvis's one-job-per-checkout lock and the stash list are shared too.
- **One lane:** `lane` names the loop (its claims are `loop:<lane>`). With `"hub_lanes": true` it claims only products
  that the Hub's products table (`rp_builder.products.lane`) puts in `hub_lane` (default: `lane`). If the Hub can't
  say, it claims nothing that pass. Don't reuse a lane name that runs on another machine (the Mac mini's `alex`, `sam`):
  each machine forgets builds it didn't start.

```json
{"enabled": false, "lane": "<this machine's lane>", "me": "<reviewer>", "hub_lanes": true, "hub_lane": "<a Hub lane>",
 "claude_config_dir": "~/.local/share/jarvis/loop/claude", "account": "<email>",
 "agents_file": "~/.config/jarvis/loop-agents.json", "products": {"<key>": {"repo": "org/name"}}}
```
Then `jarvis-loop doctor`, `jarvis-loop start --dry`, `jarvis-loop running`, `jarvis-loop stop`; `jarvis-loop start`
when you're ready. The runner's own log is `~/.local/state/jarvis/loop/runner.log`.

## v2: one agent per role, and a report per run
*(7 Dec 2026, being tried out; the design is in the v2 brief. The dispatcher above still runs v1.)*

In v2 a job (from the Hub, chat, Discord, an email or a client) goes through steps, and **each step is its own agent with one purpose**. The roles are Claude Code agent definitions in `modules/loop/agents/`, and their checklists are skills in `modules/loop/skills/`.

| Step | Role (`modules/loop/agents/`) | Writes in the run folder | Can edit? | Model |
|---|---|---|---|---|
| 1 Plan | `planner` | `SPEC.md`: goal, checkable criteria, parts, specialists, spend, questions | `SPEC.md` only | opus |
| 2 Build | `builder` (one part per call; one at a time per checkout) | commits on `jarvis/<job>`, `BUILD.md` | yes, the only one | opus |
| 3 Specialists | `seo`, `copy`, `ui-ux`, `growth`, `legal`, `data`, `security` | `SEO.md`, `COPY.md`, `UX.md`, `GROWTH.md`, `LEGAL.md`, `DATA.md`, `SECURITY.md` | **no** (review only) | sonnet; opus for legal, security |
| 4 Check | `checker` | `CHECK.md`, `evidence/`, `screens/` | only the run folder | sonnet |
| 5 Review | `reviewer` | `REVIEW.md` | **no** | opus |
| 6 QA | `qa` (as a customer, phone first) | `QA.md`, `screens/` | only the run folder | sonnet |
| 8 Report | `reporter` | the summary at the top of `REPORT.md` | `REPORT.md` only | sonnet |

- **Specialists review; the builder works.** When a job needs SEO or copy work, the builder does it using that specialist's skill (`loop-seo`, `loop-copy`, …), and the specialist then reviews it with no edit tools. So no one reviews their own work, and a reviewer can't "fix" what it should report.
- **Review-only roles** (the specialists and the reviewer) have no Edit, Write or Bash. Their final message is their file; the dispatcher saves it.
- **Every role file** has the same sections: Purpose, Inputs, Outputs (exact file names), Checklist, Evidence, Never, Ask a person when. Each is under 80 lines.
- **Skills:** `loop-house-rules` (rules every step follows), `loop-evidence` (what counts as evidence), `loop-report` (the run folder and report), and one checklist per speciality: `loop-seo`, `loop-copy`, `loop-ux`, `loop-growth`, `loop-legal`, `loop-data`, `loop-security`.

### Order, tools and project profiles (8 Dec 2026, after dry run 1)
- **Order:** plan → build → code reviews (security, copy, legal, data) **alongside** the check → app reviews (seo, ui-ux, growth, which need the checker's screenshots and rendered heads) → review → QA → report. The dispatcher's own guide is the `loop-dispatch` skill.
- **Tools** in `modules/loop/bin/`: `loop-run` (run folder, step numbers and times, the diff for reviewers, evidence-link check), `loop-shot.mjs` (screenshots and journeys with the system Chromium, no npm install), `no-model-guard.cjs` (proves zero model calls), `loop-baseline` (another commit in the same checkout, always switches back), `next-normalise.py`. `loop-report` says how long the loop's jobs took and why: per job the time per step kind, tokens (from each agent's own transcript), rounds, BLOCKs, verdict and a score, then medians and the slowest steps with their likely reason, over the run folders and the cards jarvis-loop built (`loop-report --days 7`, `--json`; `loop-report job RUN` or `loop-run stats RUN` for one job; `jarvis-loop report` runs it too). The work brief gets its one-line summary of the last 24 h.
- **Project profiles** in `modules/loop/projects/`: the gate, how to run the product locally, what can't be done on this machine, delivery. Every role reads the one the dispatcher names.
- **No request is too big:** sizes S (1 part, ≤5 criteria) and M (≤3 parts, ≤12) limit one job, never a request. Anything bigger is a programme of jobs run in order to the end (`loop-run prog`, `PROGRAMME.md`, `PROGRAMME-REPORT.md`). The builder writes a checkpoint in `PROGRESS.md` after each commit.
- **Time stamps:** every file, step, progress line, command output and screenshot carries the ISO local date and time.
- **Blocking:** the spec says which specialists block. The others' findings carry to the next job.

### The run report
Each job has one run folder (`RUN`) holding every step's files (names in the `loop-report` skill).
- **Each step ends its final message with its section**, starting with the line `<!-- report -->`: role, input, what it did, evidence links, verdict (PASS, PASS WITH NOTES, BLOCK, ASK A PERSON) and problems.
- **The dispatcher appends that section to `RUN/REPORT.md` with `loop-run finish`**, which numbers it and fills in the start and end times and the tokens it measured.
- **The reporter writes a one-page summary at the top**, between `<!-- summary:start -->` and `<!-- summary:end -->`: the result and link, what changed for the user, each criterion with its evidence, what needs a person, problems on the way, and spend.
- The template and an example filled in from a made-up run are in `modules/loop/skills/loop-report/` (`TEMPLATE.md`, `EXAMPLE.md`).

### Installing the roles
`modules/loop/link.sh` links the roles into `~/.claude/agents/` and the skills into `~/.claude/skills/` for the current user. The links point at the kit checkout, so pulling the kit updates every role.
- **It checks first:** a file or folder of yours with the same name and different content is kept and reported (exit 3); an identical copy becomes a link; its own stale links are relinked.
- **Options:** `--dry-run` shows what it would do, `--check` exits 1 if anything is missing, `--remove` takes away only its own links. `CLAUDE_DIR` points it somewhere other than `~/.claude`.
- **Using a role by hand:** `claude --agent planner`, or ask Claude Code to use the `reviewer` agent. The kit tests check every role file (`tests/roles.sh`).

Headless runs: `claude -p` stops background subagents 10 minutes after the dispatcher's last turn. The dispatcher
runs roles in the foreground and never ends its turn while one runs, and every launcher (`jarvis-claude`,
`jarvis-agent`, `jarvis-loop`, Jarvis Chat) sets `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0`. Launch a dispatcher by
hand the same way: `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0 claude -p ...`.

## Previews
Vercel blocks builds of commits whose author isn't a deploying team member (docs/DEPLOYS.md), so an agent's PR may have no preview.
- **Without a preview:** the check says so on the review card. It doesn't fail the card unless `"required": true`.
- **Turning `required` on:** do it once the product's previews build for agent PRs.
- **Protected previews:** these need the Vercel bypass secret (`bypass_env`, in `~/.config/jarvis/secrets.env`).

## Files
| File | What it is |
|---|---|
| `jarvis-loop` | the dispatcher (`tick`, `status`, `log`, `config`, `simulate`, `rehearse`, `doctor`, `review`, `pause`/`resume`, `launchd`, `on`/`off`, and the runner: `start`, `stop`, `running`, `claude`, `checkout`, `agent`) |
| `jarvis-loop-check` | the Stop hook (checks as defined on the base branch) |
| `jarvis-human` | For you: loop cards that need you, and steps from agents |
| `loop.json` | the lane's config |
| `~/.local/state/jarvis/loop/` | `events.jsonl` (the log), `status.json`, `state.json`, `runs/`, the hook settings |
| `jarvis-loop.service` / `.timer` | Linux timer (`KillMode=process`, so builds outlive the pass) |
| `~/.local/state/jarvis/loop-status.json` | the runner's status file (`jarvis-loop start` / `stop`, Windows) |
