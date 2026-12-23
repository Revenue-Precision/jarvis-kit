# shellcheck shell=bash
# tests/roles.sh: sourced by tests/run.sh. The agent-loop roles and skills (modules/loop): every role file has valid
# frontmatter and the required sections, review-only roles have no edit tools, skills they name exist, and link.sh
# links into a throwaway ~/.claude without overwriting a different file of yours.
LR=$KIT/modules/loop
out=$(python3 - "$LR" <<'PY'
import os, re, sys
root = sys.argv[1]
ROLES = "planner builder seo copy ui-ux growth legal data security checker reviewer qa reporter".split()
REVIEW_ONLY = "seo copy ui-ux growth legal data security reviewer".split()
EDIT = {"Edit", "Write", "NotebookEdit", "Bash", "MultiEdit"}
KNOWN = {"Read", "Grep", "Glob", "Edit", "Write", "Bash", "WebFetch", "WebSearch", "NotebookEdit"}
SECTIONS = ["## Purpose", "## Inputs", "## Outputs", "## Checklist", "## Evidence", "## Never", "## Ask a person when"]
skills = set(os.listdir(os.path.join(root, "skills")))
bad = []
def front(path):
    text = open(path, encoding="utf-8").read()
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not m: return None, text
    fm = {}
    for line in m.group(1).splitlines():
        k, sep, v = line.partition(":")
        if not sep or not re.fullmatch(r"[a-z-]+", k): bad.append(f"{path}: bad frontmatter line {line!r}"); continue
        fm[k] = v.strip()
    return fm, text[m.end():]
files = sorted(f[:-3] for f in os.listdir(os.path.join(root, "agents")) if f.endswith(".md"))
if files != sorted(ROLES): bad.append(f"roles: expected {sorted(ROLES)}, found {files}")
for r in files:
    p = os.path.join(root, "agents", r + ".md"); fm, body = front(p)
    if fm is None: bad.append(f"{r}: no frontmatter"); continue
    for k in ("name", "description", "tools", "model"):
        if not fm.get(k): bad.append(f"{r}: frontmatter has no {k}")
    if fm.get("name") != r: bad.append(f"{r}: name {fm.get('name')!r} != file name")
    if fm.get("model") not in ("opus", "sonnet", "haiku", "inherit"): bad.append(f"{r}: model {fm.get('model')!r}")
    if len(fm.get("description", "")) < 40: bad.append(f"{r}: description too short to pick the role")
    tools = [t.strip() for t in fm.get("tools", "").split(",") if t.strip()]
    for t in tools:
        if t not in KNOWN and not t.startswith("mcp__"): bad.append(f"{r}: unknown tool {t!r}")
    if r in REVIEW_ONLY and EDIT & set(tools): bad.append(f"{r}: review-only role has edit tools {sorted(EDIT & set(tools))}")
    for s in [s.strip() for s in fm.get("skills", "").split(",") if s.strip()]:
        if s not in skills: bad.append(f"{r}: names skill {s!r} that doesn't exist")
    pos = [body.find(s) for s in SECTIONS]
    for s, i in zip(SECTIONS, pos):
        if i < 0: bad.append(f"{r}: missing section {s!r}")
    if all(i >= 0 for i in pos) and pos != sorted(pos): bad.append(f"{r}: sections out of order")
    if "- [ ]" not in body.split("## Checklist", 1)[-1].split("## Evidence")[0]: bad.append(f"{r}: checklist has no items")
    n = open(p, encoding="utf-8").read().count("\n")
    if n > 80: bad.append(f"{r}: {n} lines (keep it under 80)")
for s in sorted(skills):
    p = os.path.join(root, "skills", s, "SKILL.md")
    if not os.path.isfile(p): bad.append(f"skill {s}: no SKILL.md"); continue
    fm, _ = front(p)
    if not fm or fm.get("name") != s or len(fm.get("description", "")) < 40: bad.append(f"skill {s}: frontmatter needs name={s} and a description")
rep = os.path.join(root, "skills", "loop-report")
for f in ("TEMPLATE.md", "EXAMPLE.md"):
    t = open(os.path.join(rep, f), encoding="utf-8").read()
    if not ("<!-- summary:start -->" in t and "<!-- summary:end -->" in t and "**Verdict:**" in t and "**Tokens / cost:**" in t):
        bad.append(f"loop-report/{f}: missing the summary markers or section fields")
print("\n".join(bad))
PY
)
check "loop roles: 13 role files, valid frontmatter, required sections in order, under 80 lines, skills exist, review-only roles can't edit${out:+:
$out}" "[ -z \"\$out\" ]"
miss=""; for r in "$LR"/agents/*.md; do
  n=$(basename "$r" .md); o=$(tr 'a-z-' 'A-Z_' <<<"$n")
  case $n in planner) o=SPEC ;; builder) o=BUILD ;; checker) o=CHECK ;; reviewer) o=REVIEW ;; ui-ux) o=UX ;; reporter) o=REPORT ;; esac
  grep -q "RUN/$o.md\|\`$o.md\`" "$r" || miss="$miss $n($o.md)"
done
check "loop roles: each names its exact output file in the run folder${miss:+:$miss}" "[ -z '$miss' ]"
check "loop roles: every role says where its REPORT section goes" "! grep -L 'REPORT' '$LR'/agents/*.md | grep -q ."

# link.sh into a throwaway ~/.claude: one of your own agents with the same name but different content is kept
CL=$T/claude-roles; mkdir -p "$CL/agents" "$CL/skills/loop-seo"
echo 'my own planner' > "$CL/agents/planner.md"; cp "$LR/skills/loop-seo/SKILL.md" "$CL/skills/loop-seo/"
CLAUDE_DIR=$CL "$LR/link.sh" --dry-run > "$T/roles-dry.log" 2>&1
check "link.sh --dry-run writes nothing" "[ ! -e '$CL/agents/builder.md' ] && grep -q 'would link' '$T/roles-dry.log'"
CLAUDE_DIR=$CL "$LR/link.sh" > "$T/roles-link.log" 2>&1; rc=$?
check "link.sh: links every role and skill, exit 3 because one of yours differs" "[ $rc = 3 ] && [ \"\$(readlink -f '$CL/agents/builder.md')\" = \"\$(readlink -f '$LR/agents/builder.md')\" ] && [ -L '$CL/skills/loop-report' ] && [ -f '$CL/skills/loop-report/TEMPLATE.md' ] && [ \"\$(find '$CL/agents' -type l | wc -l)\" = 12 ]"
check "link.sh: your different planner.md is kept, untouched" "[ ! -L '$CL/agents/planner.md' ] && [ \"\$(cat '$CL/agents/planner.md')\" = 'my own planner' ] && grep -q 'KEPT .*agents/planner.md' '$T/roles-link.log'"
check "link.sh: an identical copy becomes a link" "[ -L '$CL/skills/loop-seo' ]"
CLAUDE_DIR=$CL "$LR/link.sh" > "$T/roles-link2.log" 2>&1
nlinks=$(grep -c '^  linked ' "$T/roles-link.log")   # whatever the first run linked (roles, skills, loop-bin) is now "already linked"
check "link.sh again: nothing new, still keeps yours" "grep -q \"0 linked, $nlinks already linked, 1 kept\" '$T/roles-link2.log'"
rm "$CL/agents/planner.md"; ln -s /old/checkout/modules/loop/agents/planner.md "$CL/agents/planner.md"
CLAUDE_DIR=$CL "$LR/link.sh" > "$T/roles-link3.log" 2>&1
check "link.sh relinks its own stale links; --check then passes" "grep -q 'relinked' '$T/roles-link3.log' && CLAUDE_DIR='$CL' '$LR/link.sh' --check >/dev/null"
echo 'mine' > "$CL/agents/extra.md"
CLAUDE_DIR=$CL "$LR/link.sh" --remove > /dev/null
check "link.sh --remove takes away only its own links" "[ -z \"\$(find '$CL' -type l)\" ] && [ -f '$CL/agents/extra.md' ]"

# The loop's tools (modules/loop/bin): run folder, step numbering, evidence check, guard, baseline
LB=$LR/bin; RF=$T/loop-run
export LOOP_QUIET=1 LOOP_STATUS_FILE=$T/loop-status.tsv
# its own two-commit repo, not the kit's history: the tests must pass on a copy of the kit with no .git (kit automerge)
LRR=$T/loop-run-repo; mkdir -p "$LRR" && git -C "$LRR" init -q && echo one > "$LRR/f.txt" && git -C "$LRR" add . &&
  git -C "$LRR" -c user.name=t -c user.email=t@t commit -qm one && echo two >> "$LRR/f.txt" && git -C "$LRR" -c user.name=t -c user.email=t@t commit -qam two
"$LB/loop-run" init "$RF" --title "Test job" --repo "$LRR" --branch HEAD --base HEAD~1 --from tests > /dev/null 2>&1
check "loop-run init: JOB.md, REPORT.md with summary markers, PROGRESS.md, evidence/ and screens/" "[ -f '$RF/JOB.md' ] && grep -q 'summary:start' '$RF/REPORT.md' && [ -f '$RF/PROGRESS.md' ] && [ -d '$RF/evidence' ] && [ -d '$RF/screens' ]"
n=$("$LB/loop-run" start "$RF" copy "first review")
mkdir -p "$T/ls-runs" && ln -s "$RF" "$T/ls-runs/loop-run-test"
LS=$(HOME=$T/ls-home "$LB/loop-status" "$T/ls-runs" 2>&1); lsrc=$?
check "loop-status: lists the run folder in progress with its repo and branch, and the latest step from the status file" "[ $lsrc = 0 ] && grep -q 'loop-run-test' <<<\"\$LS\" && grep -q 'in progress' <<<\"\$LS\" && grep -qF '$LRR on HEAD' <<<\"\$LS\" && grep -q 'Latest step per run' <<<\"\$LS\""
printf 'Own file body, see evidence/missing.txt\n<!-- report -->\n## 7. Copy (review): fine\n- **Started / ended:** whatever\n- **Input:** x\n- **Verdict:** PASS WITH NOTES\n- **Problems:** None.\n' > "$T/msg.md"
"$LB/loop-run" finish "$RF" "$n" "$T/msg.md" --own COPY.md --tokens "10k in / 1k out" > /dev/null
check "loop-run finish: own file saved, section renumbered, times and tokens filled" "grep -q 'Own file body' '$RF/COPY.md' && grep -q '^## 1. Copy (review): fine' '$RF/REPORT.md' && grep -q 'Tokens / cost:\*\* 10k in / 1k out' '$RF/REPORT.md' && ! grep -q 'whatever' '$RF/REPORT.md'"
check "loop-run finish refuses to overwrite a role's file" "! '$LB/loop-run' finish '$RF' '$n' '$T/msg.md' --own COPY.md >/dev/null 2>&1"
check "loop-run evidence: a link to a missing file fails" "! '$LB/loop-run' evidence '$RF' > '$T/ev.txt' && grep -q 'MISSING  COPY.md: evidence/missing.txt' '$T/ev.txt'"
touch "$RF/evidence/missing.txt"
check "loop-run evidence: passes once the file exists" "'$LB/loop-run' evidence '$RF' >/dev/null"
mkdir -p "$T/other-run/evidence" && touch "$T/other-run/evidence/snap.tar.gz" && printf 'Base is ../other-run/evidence/snap.tar.gz\n' > "$RF/NOTE.md"
check "loop-run evidence: a ../ link into a sibling run folder is checked there" "'$LB/loop-run' evidence '$RF' >/dev/null"
rm -f "$RF/NOTE.md"
LNR=$T/line-repo; mkdir -p "$LNR/src" && printf 'a\nb\n' > "$LNR/src/one.ts" && git -C "$LNR" init -q && git -C "$LNR" add . && { grep -v '^- \*\*Repo:\*\*' "$RF/JOB.md"; printf -- '- **Repo:** `%s`\n' "$LNR"; } > "$T/job.md" && cp "$RF/JOB.md" "$T/job-orig.md" && cp "$T/job.md" "$RF/JOB.md" && printf 'See src/one.ts:2 and src/one.ts:900\n' > "$RF/NOTE.md"
le=$("$LB/loop-run" evidence "$RF" 2>&1)
check "loop-run evidence: a file:line past the file's end is flagged, a real one is not" 'grep -q "LINE PAST END  NOTE.md: src/one.ts:900" <<<"$le" && ! grep -q "one.ts:2 " <<<"$le"'
rm -f "$RF/NOTE.md"; cp "$T/job-orig.md" "$RF/JOB.md"
check "loop-run diff: diff.patch, diff-stat.txt and log.txt with the head commit" "'$LB/loop-run' diff '$RF' >/dev/null && head -1 '$RF/evidence/log.txt' | grep -q 'head [0-9a-f]\{7\}' && [ -f '$RF/evidence/diff.patch' ]"
if command -v node >/dev/null; then
  g=$(LOOP_GUARD_LOG=$T/guard.jsonl node -r "$LB/no-model-guard.cjs" -e 'fetch("https://generativelanguage.googleapis.com/v1/x").then(()=>console.log("SENT"),e=>console.log(e.message))' 2>&1)
  check "no-model-guard: a Gemini call is refused and logged as bad" "grep -q 'LOOP GUARD: model host blocked' <<<\"\$g\" && grep -q '\"bad\":true' '$T/guard.jsonl'"
  LOOP_GUARD_LOG=$T/guard-quiet.jsonl node -r "$LB/no-model-guard.cjs" -e '1'
  check "no-model-guard: a run with no calls still writes its start line" "grep -q '\"kind\":\"start\"' '$T/guard-quiet.jsonl'"
  check "loop-shot.mjs parses" "node --check '$LB/loop-shot.mjs'"
fi
G=$T/baseline-repo; git init -q "$G" && git -C "$G" -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m one && git -C "$G" -c user.email=t@example.com -c user.name=t commit -q --allow-empty -m two
b=$("$LB/loop-baseline" "$G" HEAD~1 -- git log -1 --format=%s 2>/dev/null | grep -v "^#" | grep -v "^$")
check "loop-baseline runs at the other commit and switches back" "[ '$b' = one ] && [ \"\$(git -C '$G' log -1 --format=%s)\" = two ] && git -C '$G' symbolic-ref -q HEAD >/dev/null"
hb=$("$LB/loop-baseline" "$G" HEAD~1 -- true 2>/dev/null)
check "loop-baseline output has the command header and the exit footer" 'grep -q "^# \$ loop-baseline" <<<"$hb" && grep -q "^# exit 0" <<<"$hb"'
touch "$G/dirty"
check "loop-baseline refuses a tree with changes" "! '$LB/loop-baseline' '$G' HEAD~1 -- true 2>/dev/null"
check "loop-run: step times are ISO local with offset and minutes" "grep -qE 'Started / ended:\*\* [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}[+-][0-9]{2}:[0-9]{2} → [0-9-]{10}T[0-9:]{8}[+-][0-9:]{5} \([0-9]+ min\)' '$RF/REPORT.md'"
"$LB/loop-run" cmd "$RF" t-cmd.txt -- sh -c 'echo hello; exit 3' > /dev/null; rc=$?
check "loop-run cmd: output saved with command, commit and ISO start, exit code and end; its exit code passed on" "[ $rc = 3 ] && head -2 '$RF/evidence/t-cmd.txt' | grep -q 'commit [0-9a-f]\{7\} · started [0-9-]\{10\}T' && grep -q '^hello' '$RF/evidence/t-cmd.txt' && tail -1 '$RF/evidence/t-cmd.txt' | grep -q '# exit 3 · ended [0-9-]\{10\}T'"
PG=$T/prog; "$LB/loop-run" prog init "$PG" --title "A giant app" > /dev/null
mkdir -p "$PG/j2" && touch "$PG/j2/JOB.md"; "$LB/loop-run" prog add "$PG" J1 "$RF" "First job" --size M > /dev/null; "$LB/loop-run" prog add "$PG" J2 j2 "Second job" --size S --after J1 > /dev/null
"$LB/loop-run" prog set "$PG" J1 delivered "branch x at abc1234" > /dev/null
check "loop-run prog: PROGRAMME.md lists every job in order, with status and an ISO time; set is logged" "grep -q '| 1 | \*\*J1\*\* First job | M |' '$PG/PROGRAMME.md' && grep -q '| 2 | \*\*J2\*\* Second job | S | J1 |' '$PG/PROGRAMME.md' && grep -qE '^- [0-9-]{10}T[0-9:]{8}[+-][0-9:]{5} · J1 → delivered: branch x at abc1234' '$PG/PROGRAMME.md' && [ -f '$PG/PROGRAMME-REPORT.md' ]"
check "loop-run prog set delivered: the job's own PROGRESS.md ends with its delivered line" "tail -1 '$RF/PROGRESS.md' | grep -qE '^- [0-9-]{10}T[0-9:]{8}[+-][0-9:]{5} · J1 delivered: branch x at abc1234'"
check "loop-run start/finish: a PROGRESS line per step and the run's line in the status file" "grep -q '· step 1 copy (first review) started' '$RF/PROGRESS.md' && grep -q '· step 1 copy (first review) ended: ' '$RF/PROGRESS.md' && grep -q \"^$RF\$(printf '\\t')\" '$T/loop-status.tsv'"
check "loop-run stats: wall time, agents, agent minutes, rounds and tokens per job, and per role" "'$LB/loop-run' stats '$T' > '$T/stats.txt' && grep -qE '^loop-run +M +[0-9]+m +[0-9]+ ' '$T/stats.txt' && grep -qE '^copy +[0-9]+ ' '$T/stats.txt'"
SG=$T/shared-repo; git init -q "$SG" && git -C "$SG" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base && mkdir -p "$SG/countries/fr" && echo x > "$SG/countries/fr/a.ts" && git -C "$SG" add -A && git -C "$SG" -c user.email=t@t -c user.name=t commit -q -m fr
"$LB/loop-run" init "$T/sh" --title S --repo "$SG" --branch HEAD --base HEAD~1 > /dev/null; printf -- '- **Local paths:** countries/fr/, *.fr.test.ts\n' >> "$T/sh/JOB.md"
check "loop-run shared: a France-only diff says none (skip Portugal); a shared file is listed and exits 1" "'$LB/loop-run' shared '$T/sh' | grep -q '^none' && echo y > '$SG/lib.ts' && git -C '$SG' add -A && git -C '$SG' -c user.email=t@t -c user.name=t commit -q -m lib && ! '$LB/loop-run' shared '$T/sh' > '$T/sh.txt' && grep -q 'SHARED  lib.ts' '$T/sh.txt'"
check "loop-run later: non-blocking notes go to one LATER.md per programme" "'$LB/loop-run' later '$PG' add J1 'move the button' --from ui-ux >/dev/null && '$LB/loop-run' later '$PG' list | grep -q '^1 items' && grep -qE '^- [0-9-]{10}T.* · J1 · ui-ux · move the button' '$PG/LATER.md'"
check "loop-run cmd: the header shows the priority it ran at" "LOOP_NICE=0 '$LB/loop-run' cmd '$RF' t-nice.txt -- true >/dev/null && head -2 '$RF/evidence/t-nice.txt' | grep -q 'nice 0'"
check "the loop's speed rules: packets, specialists by diff, one fix round, proof tiers, already-done check" "grep -q 'handoff packet' '$LR/skills/loop-dispatch/SKILL.md' && grep -q 'Specialists by diff' '$LR/skills/loop-dispatch/SKILL.md' && grep -q 'One fix round, at most' '$LR/skills/loop-dispatch/SKILL.md' && grep -q 'Proof matches risk' '$LR/skills/loop-evidence/SKILL.md' && grep -q 'already done' '$LR/agents/planner.md' && grep -q 'Start from the packet' '$LR/skills/loop-report/SKILL.md'"
check "loop-run prog status: each job with its run's last step" "'$LB/loop-run' prog status '$PG' | grep -q '^J1 .*delivered.*step 1 copy'"
check "no request is too big: the planner and dispatcher say so, and no role caps a request's size" "grep -q 'No request is too big' '$LR/agents/planner.md' && grep -q 'no request is too big' '$LR/skills/loop-dispatch/SKILL.md' && ! grep -rqiE 'size L|too big to|refuse.*(large|big) request' '$LR/agents'"
check "loop-run stamp: a file written without a clock gets an ISO time, once" "printf 'x\n' > '$T/s.md' && '$LB/loop-run' stamp '$T/s.md' >/dev/null && '$LB/loop-run' stamp '$T/s.md' >/dev/null && [ \"\$(grep -c 'written by' '$T/s.md')\" = 1 ] && head -1 '$T/s.md' | grep -qE '[0-9-]{10}T[0-9:]{8}'"
printf '{"file":"screens/a.png","width":390,"marks":[{"x":1,"y":2,"w":30,"h":40,"label":"here","severity":"fail"}],"consoleErrors":["boom"]}\n' > "$RF/evidence/qa-screens-log.txt"
check "loop-sheet.py: a screen sheet with each mark drawn and each measured problem listed" "python3 '$LB/loop-sheet.py' '$RF' >/dev/null && grep -q 'class=b ' '$RF/screens/index.html' && grep -q 'error: boom' '$RF/screens/index.html'"
PA=$T/prog-adopt; mkdir -p "$PA"; printf '# Plan by the planner\nJobs: P1, P2\n' > "$PA/PROGRAMME.md"
"$LB/loop-run" prog init "$PA" --title X > /dev/null; mkdir -p "$PA/p1" && touch "$PA/p1/JOB.md"; "$LB/loop-run" prog add "$PA" P1 p1 "One" > /dev/null
check "loop-run prog init keeps a planner's PROGRAMME.md and adds the live job table under it" "grep -q 'Plan by the planner' '$PA/PROGRAMME.md' && grep -q '\*\*P1\*\* One' '$PA/PROGRAMME.md'"
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"text","text":"early"}]}}' '{"type":"assistant","message":{"content":[{"type":"thinking","thinking":""}]}}' '{"type":"assistant","message":{"content":[{"type":"text","text":"# UX.md\nbody\n<!-- report -->\n## UI/UX: fine\n- **Verdict:** PASS\n"}]}}' > "$T/agent.jsonl"
n=$("$LB/loop-run" start "$RF" ui-ux); "$LB/loop-run" finish "$RF" "$n" --from-transcript "$T/agent.jsonl" --own UX.md > /dev/null
check "loop-run finish --from-transcript: the role's last message becomes its file and its section" "grep -q '^# UX.md' '$RF/UX.md' && grep -q '^## $n. UI/UX: fine' '$RF/REPORT.md' && [ -f '$RF/.loop/msg-$n.md' ]"
check "headless launchers let background subagents finish (CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=0)" "grep -q 'CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=\${CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS:-0}' '$KIT/modules/core/home/.local/bin/jarvis-claude' && grep -q 'CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=\${CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS:-0}' '$KIT/modules/agents/home/.local/bin/jarvis-agent' && grep -q 'CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS' '$KIT/modules/work/home/.local/bin/jarvis-loop' && grep -q 'Never end your turn while a role is running' '$LR/skills/loop-dispatch/SKILL.md'"
PB=$T/prog-before; mkdir -p "$PB/.loop"; printf '# P\n' > "$PB/PROGRAMME.md"
"$LB/loop-run" prog init "$PB" --title P >/dev/null 2>&1; for x in a b c; do mkdir -p "$PB/$x" && touch "$PB/$x/JOB.md"; done; "$LB/loop-run" prog add "$PB" a a "A" >/dev/null; "$LB/loop-run" prog add "$PB" c c "C" --after a >/dev/null; "$LB/loop-run" prog add "$PB" b b "B" --after a --before c >/dev/null; "$LB/loop-run" prog set "$PB" c planned "moved" --after b >/dev/null
check "loop-run prog add refuses a job with no run folder" "! '$LB/loop-run' prog add '$PB' z z Z 2>/dev/null"
check "loop-run prog add --before puts a job in its place; prog set --after changes what it waits for" "[ \"\$(cut -f1 '$PB/.loop/jobs.tsv' | tr '\n' ' ')\" = 'a b c ' ] && [ \"\$(awk -F'\t' '\$1==\"c\"{print \$5}' '$PB/.loop/jobs.tsv')\" = b ]"
# loop-report: a run folder with a fix round, its agents' transcripts, and a card jarvis-loop built, in a throwaway world
LP=$T/lr; mkdir -p "$LP/runs/job-a/.loop" "$LP/projects/-w-repo/s1/subagents" "$LP/lane/runs"
printf '# Job: Make the thing\n\n- **Repo:** `/w/acme-app`\n' > "$LP/runs/job-a/JOB.md"
printf '%s\n' "1	builder	part 1	2026-12-01T10:00:00+00:00	2026-12-01T10:30:00+00:00	PASS	unknown" \
  "2	checker		2026-12-01T10:31:00+00:00	2026-12-01T10:40:00+00:00	BLOCK	unknown" \
  "3	security		2026-12-01T10:31:00+00:00	2026-12-01T10:35:00+00:00	PASS	5,000 tokens" \
  "4	builder	round 2 fix	2026-12-01T10:41:00+00:00	2026-12-01T10:50:00+00:00	PASS	unknown" \
  "5	checker	round 2	2026-12-01T10:51:00+00:00	2026-12-01T10:55:00+00:00	PASS	unknown" \
  "6	reviewer		2026-12-01T10:56:00+00:00	2026-12-01T10:58:00+00:00	PASS WITH NOTES	unknown" > "$LP/runs/job-a/.loop/steps.tsv"
for x in "b1 builder 10:00:20 1000" "c1 checker 10:31:10 200"; do set -- $x
  printf '{"type":"user","timestamp":"2026-12-01T%sZ"}\n' "$3" > "$LP/projects/-w-repo/s1/subagents/agent-$1.jsonl"
  for i in 1 1 2; do printf '{"type":"assistant","timestamp":"2026-12-01T%sZ","message":{"id":"m%s","usage":{"input_tokens":10,"cache_creation_input_tokens":%s,"cache_read_input_tokens":99999,"output_tokens":5}}}\n' "$3" "$i" "$4" >> "$LP/projects/-w-repo/s1/subagents/agent-$1.jsonl"; done
  printf '{"agentType":"%s"}' "$2" > "$LP/projects/-w-repo/s1/subagents/agent-$1.meta.json"
done
printf '%s\n' '{"ts": "2026-12-02T09:00:00", "event": "claimed", "card": "T9-1", "product": "acme"}' \
  '{"ts": "2026-12-02T09:00:05", "event": "build_started", "card": "T9-1", "product": "acme", "agent": "acme", "branch": "loop/t9-1-acme-fix-the-login"}' \
  '{"ts": "2026-12-02T09:40:00", "event": "build_finished", "card": "T9-1", "outcome": "pr", "turns": 30}' \
  '{"ts": "2026-12-02T09:50:00", "event": "review_done", "card": "T9-1", "verdict": "pass", "blockers": 0, "tokens": 4000, "seconds": 120}' \
  '{"ts": "2026-12-02T09:50:05", "event": "stage", "card": "T9-1", "to": "PR review"}' \
  '{"ts": "2026-12-02T12:00:00", "event": "stage", "card": "T9-1", "to": "Releasing", "merged": "2026-12-02T11:50"}' > "$LP/lane/events.jsonl"
printf '{"duration_ms": 1800000, "num_turns": 30, "subtype": "success", "modelUsage": {"m": {"inputTokens": 100, "cacheCreationInputTokens": 20000, "outputTokens": 900, "cacheReadInputTokens": 500000}}}' > "$LP/lane/runs/T9-1-$(date -d '2026-12-02T09:00:05' +%Y%m%d-%H%M%S).md.json"
LRP=("$LB/loop-report" --days all --runs "$LP/runs" --lane "$LP/lane" --projects "$LP/projects")
lrm=$("${LRP[@]}" 2>&1); lrj=$("${LRP[@]}" --json 2>&1)
check "loop-report: per job the time per step kind, rounds, BLOCKs, verdict and score; a PASS after a BLOCK scores ok" "jq -e '.jobs[] | select(.id == \"job-a\") | .active_min == 54 and .wall_min == 58 and .by_kind.build == 39 and .by_kind.check == 13 and .rounds == 2 and .blocks == 1 and .verdict == \"PASS WITH NOTES\" and .score == \"ok\" and .product == \"acme-app\"' <<<\"\$lrj\" >/dev/null"
check "loop-report: tokens come from each role's own transcript (input + cache writes + output, each message once), else the dispatcher's note" "jq -e '.jobs[] | select(.id == \"job-a\") | (.steps[0].tokens == 2030 and .steps[0].tokens_source == \"transcript\" and .steps[1].tokens == 430 and .steps[2].tokens == 5000 and (.steps[2].tokens_source | startswith(\"recorded\")) and .steps[3].tokens == null)' <<<\"\$lrj\" >/dev/null"
check "loop-report: a card jarvis-loop built, with its build time and tokens from the build's result, the check, and the wait for a person" "jq -e '.jobs[] | select(.id == \"T9-1\") | .by_kind.build == 30 and .steps[0].tokens == 21000 and .steps[1].tokens == 4000 and .score == \"good\" and .verdict == \"merged\" and .wait_person_h == 2' <<<\"\$lrj\" >/dev/null"
check "loop-report: markdown has the headline, the jobs table, time per step kind and the slowest steps with a reason" "grep -q '^- \*\*2 jobs\*\*' <<<\"\$lrm\" && grep -q '^| Started | Product | Job |' <<<\"\$lrm\" && grep -q '^| build | 2 |' <<<\"\$lrm\" && grep -qE '^\| 30 \| (job-a|T9-1) ' <<<\"\$lrm\" && grep -q 'T9-1 fix the login' <<<\"\$lrm\""
check "loop-report line and job: one line for the brief; loop-run stats RUN gives the per-job record" "'$LB/loop-report' line --days all --runs '$LP/runs' --lane '$LP/lane' --projects '$LP/projects' | grep -qE '^Loop, all time: 2 jobs, median [0-9]+ min of agent work, .*slowest step: build' && '$LB/loop-run' stats '$LP/runs/job-a' | grep -qE '^ +4 +builder .* 9\.0 '"
check "loop-report reads only (no file written in the run folders) and a quiet lane says no jobs" "[ -z \"\$(find '$LP/runs' -newer '$LP/lane/events.jsonl' -type f)\" ] && '$LB/loop-report' line --runs '$T/nothing' --lane '$T/nothing' --projects '$T/nothing' | grep -q 'no jobs'"
check "the work brief gets the loop's one line, and jarvis-loop logs a build's and a check's tokens and minutes" "grep -q '__LOOP__' '$KIT/modules/work/home/.local/share/brief/prompt-work.txt' && grep -q 'PROMPT//__LOOP__' '$KIT/modules/core/home/.local/bin/morning-brief' && grep -q 'tokens=rv.get(\"tokens\"), seconds=rv.get(\"seconds\")' '$KIT/modules/work/home/.local/bin/jarvis-loop' && grep -q 'human=len(human), tokens=run_tokens(meta)' '$KIT/modules/work/home/.local/bin/jarvis-loop'"
