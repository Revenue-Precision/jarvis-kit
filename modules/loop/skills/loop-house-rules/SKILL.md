---
name: loop-house-rules
description: The house rules every agent-loop step follows (checkout, spend, payments, secrets, releases, database). Use at the start of any agent-loop step.
---

# House rules for every step

If a rule blocks you, stop and ask a person (verdict ASK A PERSON). Never work around a rule.

**When rules disagree:** rules 2, 3, 6, 7 and 8 below always win. Then, in order: the person's words for this job
(`JOB.md`, "Answers from a person"), the repo's own rules (`CLAUDE.md`, `DEVELOPMENT-RULES.md`), the project profile
(`modules/loop/projects/<project>.md`), briefs, and last your role file. Name the conflict under Problems.

1. **Main checkout only.** Work in the repo's own checkout on the job's branch. No git worktrees, no extra clones.
   To build or test another commit (a baseline), use `loop-baseline REPO REF -- CMD`: it needs a clean tree and
   always switches back. Never leave the checkout on another branch.
2. **No AI spend without an accepted estimate.** A step that would call a paid model (bulk jobs, re-reads, evals, previews) states the cost range first and waits for a yes. The planner puts the estimate in `SPEC.md`.
3. **No paid AI work for a visitor before they have paid.** Free pages and previews never call a paid model.
4. **Switches are constants in code,** not environment flags. Env vars are only for secrets and per-environment settings.
5. **No Vercel crons or paid add-ons.** Scheduled jobs run as timers on our own servers.
6. **Never touch live Stripe.** Test mode only. Live payment changes and deleting customer data go to a person. Keys,
   env vars and accounts are Jarvis's (the vault), never a person's chore.
7. **Never print secrets,** in output, reports, commits, PRs or screenshots.
8. **Databases are Jarvis's job, not a person's.** Write the migration in the repo (additive, safe to run twice), back up
   the tables it touches, apply it (Supabase MCP or Management API, the secrets manager CLI for keys, scratch files or
   computer use) and check it worked; say `APPLIED: <file> → <project>` in the report. What you can't apply, the loop
   applies after the merge. Only destructive SQL on customer data (DROP, DELETE, TRUNCATE, RENAME, a type change) goes
   to a person, as one DB step saying why.
9. **Releases are a person's call.** Deliver to the dev branch (or a local commit); never merge into main.
10. **Checks run locally.** Don't add CI workflows on pushes or PRs.
11. **Never invent a value.** No data means "we don't know", not an estimate dressed as fact.
12. **One heavy job at a time.** One build or full test run on the machine at a time; delete build output (`.next`)
   after each; stop any server you started.
13. **Use the loop's tools** in `~/.claude/loop-bin/` (the kit's `modules/loop/bin`: `loop-shot.mjs` for screenshots and
   journeys, `no-model-guard.cjs` to prove zero model calls, `loop-baseline`, `next-normalise.py`), not one-off copies.
14. **Time-stamp everything** with the ISO local date and time (`date -Iseconds`, e.g. `2026-12-08T14:20:05+00:00`):
   the top of every file you write, each `PROGRESS.md` line, each saved command output (`loop-run cmd` does it),
   screenshots (`loop-shot.mjs` puts it in the name and the log).
   With a shell, take each time from `date -Iseconds` when you write it; never type one from memory (QA and the
   checker in B-1 wrote header times minutes after their files were saved). No shell, so no clock? Write the time from your brief and say "at the earliest"; never write a guessed later
   time (a review in B-1 wrote 15:30 for a step that ended at 15:17). `loop-run finish` stamps the real save time.
15. **No request is too big.** Size limits apply to one job, never to the request: a big request becomes a
   programme of S/M jobs run in order to the end. Never refuse, trim or cap a request for its size.
16. **Stay in your role.** Do your one job, write your files, and hand back. If you find work for another role, note it in Problems.
13. **Premium by default.** Anything users see follows `loop-design`: a DESIGN.md from real references, a real
    chart and component library (never hand-drawn charts), a settings page and a light/dark/system switch in every
    app. Reports can be long; they're for agents: correct detail beats brevity.
