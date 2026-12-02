# The agent loop (`jarvis-loop`)

The agent loop turns approved cards on the Hub board into reviewed pull requests, one lane per person.
- **The dispatcher:** `jarvis-loop` is a script with no AI. Every 10 minutes it reads the board, claims a card and starts the product's agent. It then checks what the agent produced (guard, reviewer, preview) and moves the card on.
- **People decide at three points:** which cards to approve (gate A), which PRs to merge (gate B), and what to release (gate C, Fil's `jarvis-release`).
- **Everything else needing a person** shows in their **For you** list: `jarvis-human`, and Jarvis Chat's For you view.

**Revenue Precision's lanes** run on a shared Mac mini, one macOS user per person.
- Each user is signed in to that person's own Claude subscription, with Opus as the main model.
- Alex's lane builds Fil's products, and Alex reviews them. Sam's lane builds Amparo, Citius Express and Contratos na Hora.
- Setup is in **[loop-mac-mini.md](loop-mac-mini.md)**.

## What happens to a card

| Stage | Who acts | What happens |
|---|---|---|
| Idea, Bet | people | Cards come from `jarvis-backlog export --hub`, the SEO bot or people. Moving one to **Approved** is gate A. A size **L** card is never built: the loop blocks it and asks the owner to split it. |
| Approved → **Building** | `jarvis-loop` | Claims the card (`claim_task`, `claimed_by = loop:<lane>`) and runs `jarvis-agent run <product> --now`. The run uses Opus with `--max-turns` (80) and JSON output. A **Stop hook** (`jarvis-loop-check`) runs the repo's checks as they are on the base branch (`.jarvis/checks`, else typecheck, lint and tests from `package.json`), so the agent can't finish while they fail and can't weaken them by editing them. The run has no database writes, and it's stopped after `build_timeout_min` (150). |
| Building → **Checking** | `jarvis-loop` | Needs a PR into `dev`. If the agent stopped on something only a person can do ("For Alex", "Decisions", "DB steps"), the card is put **on hold** (see below), which doesn't count as a failed attempt. With no PR and no question, the card goes back to Build. |
| Checking | `jarvis-loop` | Four checks run, in this order (details below the table):<br>1. **Guard** (no AI);<br>2. **Reviewer:** a `claude -p` with no tools that blocks only on evidence;<br>3. **Second opinion** (optional): Gemini;<br>4. **Preview:** an HTTP smoke test of the PR's Vercel preview. |
| → **PR review** | the reviewer | When all pass, the card is assigned to the reviewer with one **review comment**: what changed, the metric, the preview, notes, flags, the second opinion, steps for you, and the PR link. It shows in their For you as "Review and merge: …". A failed check sends it back to Build with the blockers, at most `max_attempts` (2) times. After that it's blocked and handed to the reviewer. |
| → Releasing → Done/Measuring | `jarvis-loop` | Merged into `dev` → Releasing. When the merge commit reaches `main`, the card moves to Done, or to Measuring if it names a metric. |

**The Checking steps:**
1. **Guard** (no AI, before any model sees the diff):
   - a key-shaped string added anywhere is a hard blocker, with file and line, and the value is never repeated;
   - more than `guard.max_added_lines` (800) added lines, or changes to protected paths (migrations, `.env`, Stripe, payments, webhooks, auth, CI, `vercel.json`, `middleware.ts`), are flags on the review card;
   - a new SQL migration becomes a **DB step** for the reviewer.
2. **Reviewer:** `claude -p --output-format json` (Opus) with **no tools and no MCP servers** (`--tools ""`, `--strict-mcp-config`). The card, the PR, the file list and the diff are inlined, marked as data and not instructions, so a PR can't talk the reviewer into anything or make it run something. It **blocks only on evidence**: a file, line, a quote that's really in the diff (checked), the trigger, and what breaks. Anything else becomes a note. A check runs again only when the PR has new commits.
3. **Second opinion (optional):** Gemini via `agy -p "<rules + card + diff inlined>" --model gemini-4-neon-high`. Headless `agy` can't ask for tool permissions, so everything goes in the prompt, cut to 100 kB because Linux limits one argument to 128 kB. Being an argument, the prompt (rules, card, diff: never a secret, since the guard runs first) is visible in `ps` on that machine while it runs. It's advisory unless `second_review.blocking` is set.
4. **Preview:** an HTTP smoke test of the PR's Vercel preview: the configured paths, expected status, JSON keys and text. While the preview is still building the check waits (up to 30 minutes) instead of failing. Only https URLs on `*.vercel.app`, the template's host or `preview.hosts` are fetched, and the bypass secret goes only to those.

### On hold: when the agent needs a person
An agent writes what only a person can do under "## For <reviewer>" or "## Decisions (for <reviewer>)", with its recommendation. When that happens:
- **The card is put on hold:** it's blocked, assigned to the reviewer, and the steps are stored on the card (`qa.human`).
- **The person sees it** in For you (`jarvis-human`, Jarvis Chat) as "Unblock T26-5: …", with the questions underneath, plus a notification.
- **They answer in one step:** type the answer under the card in Jarvis Chat's For you and press *Answer and unblock*, or run `jarvis-human done hub:T26-5 "Go with Ver plano"`. That unblocks the card on the Hub and stores the answer (`qa.answers`). An answered question doesn't come back as a loose step.
- **The next build is told** what it asked and what the answer was.

Steps that don't block the build, like a DB step to run after the merge, are copied into the person's own list once. They stay there after the card is done.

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
| Database writes by agents | off | `db_writes` |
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
  - a migration that becomes a DB step;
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

## Previews
Vercel blocks builds of commits whose author isn't a deploying team member (docs/DEPLOYS.md), so an agent's PR may have no preview.
- **Without a preview:** the check says so on the review card. It doesn't fail the card unless `"required": true`.
- **Turning `required` on:** do it once the product's previews build for agent PRs.
- **Protected previews:** these need the Vercel bypass secret (`bypass_env`, in `~/.config/jarvis/secrets.env`).

## Files
| File | What it is |
|---|---|
| `jarvis-loop` | the dispatcher (`tick`, `status`, `log`, `config`, `simulate`, `rehearse`, `doctor`, `review`, `pause`/`resume`, `launchd`, `on`/`off`) |
| `jarvis-loop-check` | the Stop hook (checks as defined on the base branch) |
| `jarvis-human` | For you: loop cards that need you, and steps from agents |
| `loop.json` | the lane's config |
| `~/.local/state/jarvis/loop/` | `events.jsonl` (the log), `status.json`, `state.json`, `runs/`, the hook settings |
| `jarvis-loop.service` / `.timer` | Linux timer (`KillMode=process`, so builds outlive the pass) |
