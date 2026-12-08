---
name: loop-report
description: The agent loop's run folder and REPORT.md convention. Use when you are a step in the agent loop, to know which files to read and write in the run folder and how to write your section of REPORT.md.
---

# The run folder and REPORT.md

Every job in the agent loop has one **run folder** (`RUN`). The dispatcher gives you its path. Everything a step makes goes there, under these exact names:

| File | Written by |
|---|---|
| `JOB.md` | the dispatcher (`loop-run init`): the request as it came in, who asked, repo, branch, base |
| `PROGRESS.md` | the builder: one checkpoint line per part or commit, so a fresh builder can pick up |
| `SPEC.md` | planner (in a programme it is a link to `../SPEC-<job>.md`: open it with Read; Glob and file lists may skip links) |
| `BUILD.md` | builder (one `## Part n` per part when builders run in parallel) |
| `SEO.md`, `COPY.md`, `UX.md`, `GROWTH.md`, `LEGAL.md`, `DATA.md`, `SECURITY.md` | the specialists (review-only: your final message, saved by the dispatcher) |
| `CHECK.md` | checker |
| `REVIEW.md` | reviewer (final message, saved by the dispatcher) |
| `QA.md` | qa |
| `REPORT.md` | every step appends a section; the reporter writes the summary at the top |
| `PROGRAMME.md`, `PROGRAMME-REPORT.md` | in a programme folder above the job folders: the job list (`loop-run prog`) and the reporter's summary across jobs |
| `evidence/` | logs, command output, HTTP headers, test results (`<role>-<what>.txt`) |
| `screens/` | screenshots (`<role>-<page>-<width>.png`, e.g. `qa-pricing-390.png`) |

Every file in the run starts with the ISO local date and time it was written. A later round (sent back by the reviewer) adds `-r2`, `-r3` to new files (`BUILD-r2.md`), never overwrites the first round.
Use exactly these names (not `1-spec.md`, not `notes-*.md`): the reviewer, the reporter and `loop-run evidence` look for them.
The dispatcher saves `evidence/diff.patch`, `diff-stat.txt` and `log.txt` with `loop-run diff` before security and review.

## Start from the packet
The dispatcher's brief is a handoff packet: the job in 3 lines, the diff, what is already verified, what you check,
the proof tier and where to look. Start there. Open only the files it points to, plus what your own checklist needs
for the items you check; don't read every file in the run folder, and don't redo what it lists as verified unless
your checklist says you must run it yourself. If the packet is missing something you need, read that one thing and
say so under Problems ("for the loop"), so the next packet has it.

## Your section of REPORT.md

End your final message with your section. It starts with the exact line `<!-- report -->`. The dispatcher runs `loop-run finish`, which saves everything before that line as your own file (if you can't write files), appends the section to `REPORT.md` with the step number, and fills in the times and tokens. Don't number your heading and don't write times or tokens: the script does. If you can write files, also save your whole final message to `RUN/.loop/msg-<n>.md` (n is the step number in your brief), so the dispatcher doesn't have to copy it. Never edit `REPORT.md` yourself (the reporter's summary aside). Use this shape (copy from `TEMPLATE.md` next to this file):

```
## <n>. <Role> (<mode>): <one line of what happened>
- **Started / ended:** (dispatcher fills in)
- **Input:** the files, branch and commit, URLs you were given
- **What I did:** 2 to 5 plain lines
- **Evidence:** links, relative to RUN (`evidence/seo-head.txt`, `screens/qa-home-390.png`), `path/to/file.ts:42`, PR or preview URLs
- **Verdict:** PASS | PASS WITH NOTES | BLOCK | ASK A PERSON
- **Problems:** each one with where, what breaks, and the fix you suggest. "None" if none.
- **Tokens / cost:** (dispatcher fills in; "unknown" if not measured)
```

- Plain English, short sentences. No praise, no filler.
- A BLOCK or ASK A PERSON names exactly what must change or what must be decided, with your recommendation.
- Never paste a secret, a token, a customer's personal data or a full log into the report. Link the evidence file instead.

## The summary (reporter only)

The reporter puts a one-page summary at the top, between `<!-- summary:start -->` and `<!-- summary:end -->`, above the step sections. See `TEMPLATE.md` and the filled-in `EXAMPLE.md`.
