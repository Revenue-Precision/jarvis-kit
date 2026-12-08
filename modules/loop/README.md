# Agent loop v2: roles and skills

- `agents/`: one Claude Code agent definition per loop role (planner, builder, the seven specialists, checker, reviewer, qa, reporter).
- `skills/`: the shared checklists (`loop-seo`, `loop-copy`, …), the house rules, the evidence rules and the run-report convention (`loop-report`, with `TEMPLATE.md` and `EXAMPLE.md`).
- `skills/loop-dispatch`: how the dispatcher runs a job (order, parallel steps, sizes, briefs, who blocks).
- `bin/`: the loop's tools, used by every role and the dispatcher, no npm install:
  - `loop-run`: run folder (`init`), step numbers and times (`start`, `finish`), the diff for reviewers (`diff`), evidence links that must exist (`evidence`), `status`.
  - `loop-shot.mjs`: screenshots and short journeys at phone and desktop widths with the system Chromium (stubs, cookies, text checks, sideways overflow, a log line per picture). Blocks model hosts.
  - `no-model-guard.cjs`: preload into a server or test run (`NODE_OPTIONS=--require …`); logs outbound hosts and refuses model hosts and live Stripe keys.
  - `loop-baseline`: run a command on another commit of the same checkout and always switch back (no worktree).
  - `next-normalise.py`: a Next.js build's pages with hashes taken out, for "pages unchanged" checks.
- `projects/`: one profile per product (gate, how to run it locally, what can't be done here, delivery).
- `link.sh`: links them into `~/.claude/agents` and `~/.claude/skills` for this user; never overwrites a different file (`--dry-run`, `--check`, `--remove`).

This folder isn't an install module: `install.sh` doesn't copy it. The full description is in `docs/agent-loop.md` (the v2 section).
