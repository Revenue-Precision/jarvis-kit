# The agent loop (`jarvis-loop`)

The agent loop turns cards on the Hub board into reviewed pull requests, one lane per person. A small dispatcher
with no AI (`jarvis-loop`) reads the board every 10 minutes, claims a card and starts the product's agent. It then
checks what the agent produced and moves the card on. People decide at three points: which bets to approve, which
PRs to merge, and which releases to ship.

Revenue Precision's lanes run on a shared Mac mini. Each lane is a macOS user signed in to that person's own
Claude subscription (Opus is the main model), so a lane spends its own person's usage. Ownership: Fil owns the
products, Alex does the technical review, and Sam owns Amparo, Citius Express and Contratos na Hora.

## What happens to a card

| Stage | Who acts | What happens |
|---|---|---|
| Idea, Bet | people | Cards come from `jarvis-backlog export --hub`, the SEO bot or people. Moving a card to **Approved** is gate A. |
| Approved → **Building** | `jarvis-loop` | It claims the card (`claim_task`, `claimed_by = loop:<lane>`) and runs `jarvis-agent run <product> --now`. That run uses Opus, `--max-turns` (80 by default), keeps Claude's JSON answer, and has a **Stop hook** (`jarvis-loop-check`) that runs the repo's typecheck, lint and tests. The agent can't finish while they fail. |
| Building → **Checking** | `jarvis-loop` | The run must have opened a PR into `dev`, or the card goes back. Human steps in the agent's report ("For Alex", "Decisions", "DB steps", read by jarvis-human's parser) are posted on the card. |
| Checking | `jarvis-loop` | **Reviewer:** a read-only `claude -p` that only gets the card, the PR and the diff, plus `gh pr view/diff` for that one PR. It blocks only on evidence: file, line, a quote that is really in the diff, the trigger and what breaks. Anything else becomes a note. An optional second opinion comes from Gemini (`agy -p … --model gemini-4-neon-high`, with everything pasted into the prompt). **Preview:** the PR's Vercel preview, found through GitHub deployment statuses or the branch URL, gets an HTTP smoke test of the configured paths. |
| → **PR review** | the reviewer | When both pass, the card is assigned to the reviewer (so it shows in their "For you" list) with one review comment: what changed, the metric, the preview result, notes and the PR link. If a check fails, the card goes back to Building with the blockers, at most `max_attempts` times. After that it is blocked and handed to the reviewer. |
| → Releasing → Done/Measuring | `jarvis-loop` | Once the PR is merged into `dev` the card moves to Releasing. When the merge commit reaches `main` (Fil's `jarvis-release`), it moves to Done, or to Measuring if the card names a metric. |

**Limits:**
- one card per product in Building or Checking, across all lanes;
- no new build while the reviewer already has `max_open_reviews_per_reviewer` cards (2) waiting in PR review;
- one agent per repo (`jarvis-agent`'s lock);
- `not_before`;
- the hours in `loop.json`, on weekdays only.

A lane only touches cards it has claimed. Loop runs also can't use Supabase's `apply_migration` or `execute_sql` (`"db_writes": false`, the default).
An agent that needs a migration writes it in the PR and lists it under "DB steps" for the reviewer.

## Setting up a lane

1. **The Hub** needs migration `0158_agent_loop.sql`: card fields, the `products` table with owners, and `claim_task`. It also needs the MCP changes: `claim_task` and `add_task_comment`, and `product`/`stage` filters and fields on the task tools. Until then `jarvis-loop` can't claim cards.
2. **`~/.config/jarvis/loop.json`:** see `jarvis-loop --help`. The team's PGOU lane is in `profiles/server/home/.config/jarvis/loop.json`.
3. **Cards:** `jarvis-backlog export --hub --product pgou --dry`, then without `--dry`. Move the cards you want built to **Approved**.
4. **Try one pass:** `jarvis-loop tick --dry` says what it would do. `jarvis-loop status` lists the lane's cards.
5. **Switch it on:** `jarvis-loop on`, then:
   - **Linux:** `systemctl --user enable --now jarvis-loop.timer`.
   - **macOS:** `jarvis-loop launchd --install` (a LaunchAgent every 10 minutes, `AbandonProcessGroup` so builds outlive the pass).

### The Mac mini (one macOS user per lane)
For each person (`jarvis-alex`, `jarvis-fil`, `jarvis-sam`), signed in as that user:
1. **Tools:** `brew install bash coreutils util-linux jq gh python node` (the scripts use GNU `date`, `flock` and bash 4+; the LaunchAgent puts `gnubin` and Homebrew first on PATH).
2. **Logins:** `claude` with the person's own subscription, `gh auth login` as the person, and the Hub MCP server in `~/.claude.json` with the person's own `rpmcp_…` key.
3. **Scripts:** copy into `~/.local/bin`: `jarvis-loop`, `jarvis-loop-check`, `jarvis-agent`, `jarvis-claude`, `jarvis-trust`, `jarvis-backlog`, `jarvis-human`, `jarvis-notify`, `jarvis-log`.
4. **Product repos:** clone them once into `~/Work`. Each one gets its agent in `~/.config/jarvis/agents.json` (`jarvis-agent seed <name>`).
5. **Vercel bypass secrets:** in `~/.config/jarvis/secrets.env` (mode 600), if the previews are protected.

## Previews

Vercel blocks builds of commits whose author isn't a deploying team member (docs/DEPLOYS.md), so an agent's PR may
have no preview. The preview check then says so on the review card ("no deployment for this branch"). It doesn't
fail the card unless `"required": true`. Turn `required` on once the product's previews build for agent PRs.

## Files

| File | What it is |
|---|---|
| `jarvis-loop` | the dispatcher (`tick`, `status`, `review <card>`, `launchd`, `on`/`off`) |
| `jarvis-loop-check` | the Stop hook |
| `loop.json` | the lane's config |
| `~/.local/state/jarvis/loop/` | runs (report, `.rc`, `.json`), the hook settings, state |
| `jarvis-loop.service` / `.timer` | Linux timer (`KillMode=process`) |
