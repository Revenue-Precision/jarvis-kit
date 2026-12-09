---
name: loop-dispatch
description: How the dispatcher runs one agent-loop job end to end (run folder, step order, what runs in parallel, briefs, rounds, delivery, the report). Use when you are the dispatcher, not a role.
---

# Running a job (the dispatcher)

Quality and autonomy first, speed next: the loop's own overhead is the cost to cut (8 Dec round 2: jobs took
60–80 min with 9–13 agents; a build takes 25 s). Fewer agents, short packets, one fix round.

You route work; you never do a role's work. Every step is a role agent. You save outputs, keep the run folder
straight, and decide the next step. The scripts are in `~/.claude/loop-bin/` (`$LOOP` below; the kit's `modules/loop/bin`, linked by `link.sh`).

## 1. Open the run
- `$LOOP/loop-run init RUN --title … --repo … --branch … --base … --from …`. Paste the request into `JOB.md` as it came.
- Before the planner: `git log --oneline -20` on the base and a grep for the request's key names. Work already done
  (fr-1-sync: a merge already made took 6 agents and 17 min) gets no plan: note "already done" in PROGRESS.md, run
  only the checker's gate if the profile asks, and deliver.
- Run the planner's "Commands for the dispatcher to try" on the base and save them (`loop-run cmd`); a command that
  can't pass goes back to the planner before the build.
- Read the project profile (`modules/loop/projects/<project>.md`) if there is one; pass its path to every role.
- One job per run folder. Several jobs at once: one folder each.

## 2. The order
| Step | Roles | Runs in parallel with |
|---|---|---|
| Plan | planner | other jobs' plans and reviews |
| Build | builder, **one at a time per checkout** (one part per call) | read-only steps of other jobs |
| Check + specialists | checker, and **only** the specialists whose area the diff touches, in one message | each other, once |
| Fix (at most once) | builder, on blocking findings only | – |
| Recheck | checker: only what the fix touched | – |
| Review | reviewer | other jobs |
| QA | qa, when users see a change | other jobs' read-only steps |
| Report | reporter, after `loop-run evidence` passes | anything |

Specialists by diff (`evidence/diff-stat.txt`), not by habit; each runs once per job:
| The diff touches | Specialist |
|---|---|
| words users read (content, messages, legal pages) | copy |
| metadata, sitemap, robots, structured data, page routes | seo |
| a screen's layout or a flow | ui-ux (defects and taste, `loop-design`) |
| checkout, pricing, a promise or a legal page | legal, growth |
| routes, auth, payments, cookies, env, headers, dependencies | security |
| data sources, imports, computed values | data |
Nothing in a row: that specialist doesn't run, even if the spec lists it; say so in PROGRESS.md. App-review
specialists (seo, ui-ux) read the checker's screens from the previous round or shoot their own with `loop-shot`;
they don't wait for a second pass.

- Before each step: `n=$(loop-run start RUN <role> "<label>")`. After it: save the final message to a file and run
  `loop-run finish RUN $n msg.md [--own COPY.md] --tokens "<from the agent result>"`. Never type a section by hand.
  `start` and `finish` write the PROGRESS.md line, the status file and a desktop notification for you: don't write
  step lines yourself. `loop-run stats DIR` gives time and tokens per step, role, job and size.
- Roles that can write save their message as `RUN/.loop/msg-<n>.md`. For review-only roles use
  `loop-run finish RUN n --from-transcript <the agent's output file> --own UX.md`; never retype a message. Give each
  role its step number in the brief, and its opening time copied from `RUN/.loop/steps.tsv` (`awk -F'\t' -v n=$n
  '$1==n{print $4}' RUN/.loop/steps.tsv`); never write a time you did not read. `--own` is only for review-only roles;
  a role that writes its own file (CHECK-r2.md, BUILD-r2.md) is finished without it.
- A job in parts: tell the first builder part to shoot every "before" screen in the spec (all parts' pages) on the base
  before its first edit. If that was missed, a later part takes them with `loop-baseline` on the base commit.
- Before security and the reviewer: `loop-run diff RUN` (they have no shell; they read `evidence/diff.patch`).
- **Never end your turn while a role is running.** In a headless run (`claude -p`) the CLI stops background
  subagents 10 minutes after your last turn ends, and a builder dies mid-part. Run roles in the foreground: one Agent
  call per role, or several in one message for steps that run in parallel (they run together; the call returns when
  all are done). Only end your turn when no role is running. Launchers set `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0`
  as a second guard.
- `loop-run shared RUN` before the check: "none" means the diff touches no shared code, so the checker skips the
  other country's build and the "unchanged" diff. Put its output in the checker's packet.
- When the checker will run `loop-baseline` (a Portugal-unchanged or before/after comparison), don't run code
  reviews alongside it: the baseline checks out another commit and a reviewer reading files sees the wrong code (B-2's
  security review caught `caps.ts` at the base mid-review). Run them after the checker, or tell them to cite changed
  files only from `evidence/diff.patch`.
- Run the specialists the diff calls for (table above), blocking or not, all in one message with the checker;
  before the reviewer, tick them off against `loop-run status`. A specialist the spec named but the diff didn't call
  for gets a PROGRESS.md line saying why.
- No QA step when the spec's Screens list says nothing users see changes (B-2: guards, caps, tests). Note it in
  PROGRESS.md; the reviewer confirms the diff changes no page, text or flow, or asks for QA.
- Builds are heavy: one build on the machine at a time, `.next` deleted after each. A checker and a builder never
  run together on one checkout. `loop-run cmd` runs at normal priority when the loop is the only agent, nice 10 when
  other Jarvis agents run (`LOOP_NICE` overrides).

## 3. Size: no request is too big
- Sizes limit one job, never a request. S: 1 part, up to 5 criteria. M: up to 3 parts, 12 criteria.
- Bigger is a **programme**: `loop-run prog init PROG`, the planner writes `PROGRAMME.md` and a `SPEC-<job>.md` per
  job, you `loop-run prog add` each job with its own run folder (`loop-run init`; link its spec in: `ln -s ../SPEC-<job>.md <job>/SPEC.md`, never a copy: the planner
  updates the programme's specs as carried items arrive, and copies go stale), and
  run them in order to the end, one checkpoint after each (`loop-run prog set … delivered "<branch> <commit>"`).
  A job that stops goes to "Needs a person" and the next job that doesn't depend on it carries on.
- Non-blocking findings go to the programme's one `LATER.md` (`loop-run later PROG add <job> "<note>" --from <role>`),
  not to the planner and not into new jobs. A finding becomes a job only if it blocks the programme's goal or a person
  says so. Round 2 grew France from 11 to 14 jobs from polish notes; that is what this stops.
- After the last job, the reporter writes `PROGRAMME-REPORT.md`. Never trim a request to fit.
- The builder gets one part per call and writes a checkpoint line in `PROGRESS.md` after each commit. A builder that
  runs out of context is restarted from `PROGRESS.md`, not from scratch.

## 4. Briefing a role: the handoff packet
Every role gets a packet; it starts warm and doesn't re-read the run folder. Keep it under 25 lines:
```
Run RUN · step N · round R · started <from steps.tsv> · now <ISO time>
Repo ~/Work/… · branch … · commit … · profile modules/loop/projects/<p>.md
Job (3 lines): what the customer gets; the parts; what is out.
Diff: <diff-stat summary: files, + / - lines; `loop-run shared`: none | the shared files>
Already verified: <what earlier steps proved, with evidence links; don't redo it>
You check: <exactly this role's items, e.g. "AC 2, 4 and 7 on the built FR pages; Portugal skipped (no shared code)">
Proof: full | light (see loop-evidence "Proof matches risk")
Look at: <the 3–6 files, evidence and screens that matter>
```
The packet is the dispatcher's summary of facts (diff, evidence, what passed), never its opinion of the job.

Also give the current ISO time (roles without a shell have no clock; `loop-run finish` also stamps the files it saves). Give: the run folder path, the step number, its round, the repo, branch and commit, the project profile, which part
(builder) and what's new since last round. Don't paste your own conclusions into a review brief.
Use the file names the roles and `loop-report` give (`BUILD-r2.md`, `CHECK-r2.md`, never "a Round 2 section"): a brief
that renames a file wins over the role file and splits the record. Don't tell a role its tools; its role file does.
A brief that lists evidence files reads as the whole list: include every file the role's own file asks for in this
job (the checker's `checker-heads.txt` when seo or copy is in the spec), or say "and what your role file asks".

## 5. Who blocks, and one fix round
- The spec lists the blocking specialists. A non-blocking finding goes to `LATER.md` (§3), not into this job.
- Default when a person said so: legal never blocks; its findings go to `LATER.md` and to "Needs a person".
- **One fix round, at most.** The builder fixes blocking findings and cheap notes (a one-line copy fix) together, once.
  The checker then reruns only what the fix touched: `vitest related` on the fix's files, the pages it changed, plus
  one full `vitest run`; no full rebuild of the other country unless the fix touched shared code.
- Still blocked after that round, or a reviewer BLOCK after it: stop, "Needs a person". No round 3.
- A checker BLOCK that is a spec contradiction (fr-4 AC 7), not a product fault: the dispatcher asks the planner to
  amend the AC, and the job goes on without a build round.

## 6. Questions
Questions in SPEC.md each carry a default. Continue on the defaults unless the question is about money, live
systems, a database write, a legal call or a release: those stop that part of the job and go under "Needs a person".

## 7. Deliver and report
- Delivery per the project profile (a PR, a commit to dev, or local commits on the job branch).
- `loop-run evidence RUN > RUN/evidence/evidence-check.txt`; fix missing links (re-run the role) before the reporter.
- Then the reporter. Then send its short message to whoever asked.

Brief the reporter with the loop fixes you made during the run (kit commits and what each fixed), so it doesn't
report a fixed tool as still broken.

## 8. After a restart
A role killed mid-step (a restart, the 10-minute stop): read its PROGRESS.md lines and `git log`/`git status` on the
branch, keep what it committed, check any uncommitted file, and start the step again with a brief that says what is
done and what is left. Note it under Problems.
`loop-run status RUN` (or `prog status`) shows steps still "(running)". Resume that agent if you can (it keeps its
context), else start the step again with the same number's brief; note it under Problems.

## 8b. Size of the loop by job
- A new small app: one builder part (the planner's design-system setup and features together), then check with
  ui-ux (taste included), one fix round, review, QA. Aim for about 30 minutes; never skip DESIGN.md or taste.
- S (copy, small UI, one part): plan (one screen), build, check with the specialists the diff calls for, QA, report.
  The reviewer stays (about 2 min a job): it reads the packet, the diff and the checker's table, nothing else.
- M: the full order above. L or risky (payments, security, data, other-country): full order and full proof.

## 9. Load
Your own heavy work counts too (a kit test run, a build): while a checker runs a suite or a build, start nothing
heavy. Read-only agents are fine.

## 10. Improve the loop
Anything you had to do by hand goes in "Problems on the way" and, if it will happen again, into the role files.
