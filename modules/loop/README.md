# Agent loop v2: roles and skills

- `agents/`: one Claude Code agent definition per loop role (planner, builder, the seven specialists, checker, reviewer, qa, reporter).
- `skills/`: the shared checklists (`loop-seo`, `loop-copy`, …), the house rules, the evidence rules and the run-report convention (`loop-report`, with `TEMPLATE.md` and `EXAMPLE.md`).
- `link.sh`: links them into `~/.claude/agents` and `~/.claude/skills` for this user; never overwrites a different file (`--dry-run`, `--check`, `--remove`).

This folder isn't an install module: `install.sh` doesn't copy it. The full description is in `docs/agent-loop.md` (the v2 section).
