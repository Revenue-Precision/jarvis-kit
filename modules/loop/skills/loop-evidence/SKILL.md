---
name: loop-evidence
description: What counts as evidence in the agent loop, and what doesn't. Use when you check, review or test a job and must back a PASS or a BLOCK.
---

# Evidence in the agent loop

A claim without evidence is a note, not a finding. A PASS without evidence is not a PASS.

## Counts as evidence
- **A file and line** in the job's branch, with a short quote that is really there: `app/pricing/page.tsx:42 "Start for €0"`.
- **Command output saved to a file** in `RUN/evidence/`, with the command, branch, commit and ISO time at the top and the exit code at the end (`loop-run cmd` writes both): tests, typecheck, build, lint, `curl -sI`, a sitemap fetch. Output with no commit in it is the saver's word only.
- **A screenshot** in `RUN/screens/`, named for the role, page and width, taken from the real app (local build or preview) with `loop-shot.mjs`, which logs the commit, time, hash and text checks in `evidence/<role>-screens-log.txt`. Say which requests were stubbed.
- **A URL with what it returned:** status, the relevant header or the text found, and when.
- **A test-mode result:** a Stripe test-mode payment id, an email in the test inbox, a row in a local or test database.
- **A golden point** checked against a known answer, with the source and its as-of date.

## Doesn't count
- "Looks fine", "should work", "I believe", or the builder's own word for it.
- A screenshot of a page you didn't load, or of a different commit.
- Output you didn't run or read in this run.
- Anything from a live payment, live customer data or a production write.

## Measured vs opinion (from Verity, the Hub's QA checker)
- Code decides, a role's opinion advises. A BLOCK rests on something measured (a failed check, a status, an error
  in the log, exact text) or a file:line; an impression alone is a note.
- `file:line` is the line in the file at the reviewed commit. A line number read from `evidence/diff.patch` is cited
  as `diff.patch:N`, never as the file's line (`loop-run evidence` flags a file:line past the file's end).
- Each problem has a stable key `<page>/<width>/<kind>`, so the next run can say new, still, fixed or broke again.
  Only new or broke-again problems block; "still" goes to the carry-over list unless the spec is about it.
- Known issues a person accepted live in `projects/<project>-known.md` (key, reason, who, when). Matches are listed
  as "Known, not counted". Notes a person called not useful go there too, and aren't repeated for 90 days.

## Proof matches risk
- **Full proof** when the diff touches payments, security (auth, cookies, headers, secrets), data a customer is shown,
  or shared code another country builds: the whole gate, both builds, the "unchanged" diff, a row per criterion.
- **Light proof** for copy and small UI that touch one country only: the related tests pass, one full `vitest run`,
  that country's build, and one screenshot per changed page with its `--expect` text. No evidence list per AC: one
  table row per criterion that points at the test or screenshot is enough.
- Skip the other country's build and "unchanged" diff when `loop-run shared RUN` says "none". Say so in one line.
- The dispatcher's packet says which tier; a role that finds the diff riskier than the packet says (a shared file, a
  price) moves up to full proof and says why.

## Rules
- Evidence is written once. Never rename a picture or edit a log line after it was written; a later round shoots
  under a new name (`p3-r2-…`) and the earlier files stay as they are, so the log and the pictures keep matching.
- Tie each acceptance criterion in `SPEC.md` to at least one piece of evidence, or say plainly that it's missing.
- Say which commit the evidence is for. Evidence for an older commit is stale after new commits.
- A BLOCK needs: where (file:line or URL), the trigger, what breaks for whom, and the smallest fix.
- A baseline an AC compares against must exist before the build starts, or be made by a named part.
- Another role's evidence is a pointer, not your proof: if your checklist says run it, run it.
- Keep secrets out: cut tokens, keys, cookies and personal data from saved output before writing it.
