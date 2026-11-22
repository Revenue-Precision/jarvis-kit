Code-check pass for {{TITLE}}, {{DATE}}.
In the repo's checkout on a fresh branch from origin/{{BASE}} (never a worktree or clone): install dependencies, then run what the repo has: typecheck, lint, unit tests,
build (in that order; note how long each took and whether it passed). Then:
- dependencies: npm audit / pnpm audit (production deps first) and {{INPUT_DIR}}/dependabot.json (open Dependabot
  alerts Jarvis fetched); outdated majors only as information.
- quick code health: TODO/FIXME that look like real bugs, dead env vars, obvious security smells (secrets in code, SQL
  built from strings, missing auth checks on API routes).
Fix what is safe and small on its own branch: a failing test or type error on {{BASE}}, a lint error, a patch/minor
dependency bump that fixes an advisory (one branch for dependency bumps, run the full checks after). Never do major
upgrades or refactors here; list them instead.
In your report add a section "CHECKS" with one line per check: "<name>: pass|fail|missing (<seconds>s)" and a section
"FINDINGS" with one line per thing a human should know (severity: high|medium|low).
