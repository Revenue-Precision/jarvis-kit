# Agent loop v2: roles and skills

- `agents/`: one Claude Code agent definition per loop role (planner, builder, the seven specialists, checker, reviewer, qa, reporter).
- `skills/`: the shared checklists (`loop-seo`, `loop-copy`, …), the house rules, the evidence rules and the run-report convention (`loop-report`, with `TEMPLATE.md` and `EXAMPLE.md`).
- `skills/loop-dispatch`: how the dispatcher runs a job (order, parallel steps, sizes, briefs, who blocks).
- `bin/`: the loop's tools, used by every role and the dispatcher, no npm install:
  - `loop-run`: run folder (`init`), step numbers and times (`start`, `finish`), the diff for reviewers (`diff`), evidence links that must exist (`evidence`), `status`.
  - `loop-shot.mjs`: screenshots and short journeys at phone and desktop widths with the system Chromium (stubs, cookies, locale and time zone, text checks). Each picture gets a log line with what was measured (load time, console errors, 5xx, broken links, sideways overflow, stopped writes) and marks (boxes on the picture, kept as data). Settles the page first; blocks model hosts; `--read-only` refuses writes.
  - `no-model-guard.cjs`: preload into a server or test run (`NODE_OPTIONS=--require …`); logs outbound hosts and refuses model hosts and live Stripe keys.
  - `loop-sheet.py`: the screen sheet (`screens/index.html`): every picture with its marks drawn over it and its measured problems.
  - `loop-baseline`: run a command on another commit of the same checkout and always switch back (no worktree).
  - `loop-report`: how long each job took, its tokens, rounds, BLOCKs, verdict and score; totals, medians and the slowest steps with the likely reason, over run folders and jarvis-loop's cards (`--days N`, `--json`, `job RUN`, `line` for the morning brief).
  - `loop-status`: a live view of the loop's jobs (running units, each run folder's state, repo and branch, latest step); `watch -c -n 10 ~/.claude/loop-bin/loop-status`.
  - `next-normalise.py`: a Next.js build's pages with hashes taken out, for "pages unchanged" checks.
- `projects/`: one profile per product (gate, how to run it locally, what can't be done here, delivery).
- `link.sh`: links them into `~/.claude/agents` and `~/.claude/skills` for this user; never overwrites a different file (`--dry-run`, `--check`, `--remove`).

This folder isn't an install module: `install.sh` doesn't copy it. The full description is in `docs/agent-loop.md` (the v2 section).
