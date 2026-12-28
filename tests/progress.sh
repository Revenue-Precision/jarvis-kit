# shellcheck shell=bash
# tests/progress.sh (sourced by tests/run.sh): jarvis-progress in a throwaway world — Claude Code transcripts of
# finished and running background agents, a jarvis-agent job, no loop — with the time fixed by --now.
PG=$T/progress; PP=$PG/projects/-w-repo; mkdir -p "$PP/s1/subagents" "$PG/jobs/0101-100000-acme" "$PG/jobs/0101-090000-acme" "$PG/cache"
JP="$KIT/modules/core/home/.local/bin/jarvis-progress"
pg_agent() {   # pg_agent ID "description" START_HH:MM MINUTES finished(1|0) [tool-call description]
  local f=$PP/s1/subagents/agent-$1.jsonl k end
  end=$(date -u -d "2026-12-01T$3:00Z + $4 minutes" +%H:%M)
  # a line copied in ahead of the task, with an older time of its own: not the start
  printf '{"type":"attachment","timestamp":"2026-11-30T08:00:00Z","attachment":{"type":"queued_command"}}\n' > "$f"
  printf '{"type":"user","timestamp":"2026-12-01T%s:00Z","message":{"role":"user","content":"%s, please"}}\n' "$3" "$2" >> "$f"
  printf '{"type":"assistant","timestamp":"2026-12-01T%s:30Z","message":{"content":[{"type":"tool_use","id":"t1-%s","name":"Read","input":{"file_path":"/w/repo/app/page.tsx"}}]}}\n' "$3" "$1" >> "$f"
  # a line every 10 minutes (a pause of more than 45 minutes would end the job's first stretch), the last at the end
  for ((k = 10; k < $4; k += 10)); do printf '{"type":"user","timestamp":"2026-12-01T%s:00Z","message":{"content":[]}}\n' "$(date -u -d "2026-12-01T$3:00Z + $k minutes" +%H:%M)" >> "$f"; done
  printf '{"type":"assistant","timestamp":"2026-12-01T%s:00Z","message":{"content":[{"type":"tool_use","id":"t2-%s","name":"Bash","input":{"command":"npm test","description":"%s"}}]}}\n' "$end" "$1" "${6:-Run the tests}" >> "$f"
  if [ "$5" = 1 ]; then printf '{"agentType":"general-purpose","description":"%s","finished":true}' "$2"; else printf '{"agentType":"general-purpose","description":"%s"}' "$2"; fi > "$PP/s1/subagents/agent-$1.meta.json"
}
# six finished app builds: 10, 20, 30, 40, 50 and 60 minutes (median 35): 4 in 5 finish within about 53
i=0; for m in 10 20 30 40 50 60; do i=$((i+1)); pg_agent "b$i" "Build the page $i" "0$i:00" "$m" 1; done
pg_agent r1 "Build the pricing page" "10:00" 9 0 "Run the pricing tests"   # 10 minutes in at 10:10
pg_agent r2 "Fix the login" "09:00" 69 0                                    # 70 minutes in: longer than any past job
pg_agent q1 "Stopped one" "10:00" 5 0; sed -i 's/}$/,"stoppedByUser":true}/' "$PP/s1/subagents/agent-q1.meta.json"
# a running jarvis-agent job (this shell's pid is its process) and a finished one that never got going (12 s)
printf '{"id":"0101-100000-acme","task":"Acme: Write the weekly review","status":"running","started":"2026-12-01T10:05:00Z","pid":%s,"session":"sess-1"}' "$$" > "$PG/jobs/0101-100000-acme/job.json"
printf '{"id":"0101-090000-acme","task":"Acme: Build it","status":"done","started":"2026-12-01T09:00:00Z","finished":"2026-12-01T09:00:12Z"}' > "$PG/jobs/0101-090000-acme/job.json"
{ printf '{"type":"assistant","timestamp":"2026-11-20T10:00:00Z","message":{"content":[{"type":"tool_use","id":"old","name":"Bash","input":{"description":"An older run"}}]}}\n'
  printf '{"type":"user","timestamp":"2026-12-01T10:05:01Z","message":{"content":"go"}}\n'
  printf '{"type":"assistant","timestamp":"2026-12-01T10:06:00Z","message":{"content":[{"type":"tool_use","id":"n1","name":"Grep","input":{"pattern":"TODO"}}]}}\n'; } > "$PP/sess-1.jsonl"
PGA=(--projects "$PG/projects" --jobs "$PG/jobs" --no-loop --now 2026-12-01T10:10:00Z)
export JARVIS_PROGRESS_PS=$PG/ps JARVIS_LOOP_STATE=$PG/loop; : > "$PG/ps"; mkdir -p "$PG/loop"   # never this computer's own processes or loop
export JARVIS_PROGRESS_LOG=$PG/log.json   # never the log of the person running the tests
pj=$(XDG_CACHE_HOME=$PG/cache "$JP" --json "${PGA[@]}" 2>&1)
check "jarvis-progress: the time left is one 4 in 5 past jobs of its kind finish within, with a low end, said with the history it used" \
  "jq -e '.running[] | select(.description == \"Build the pricing page\") | .kind == \"build\" and .elapsedMin == 10 and .leftMin == 50 and .leftLowMin > 5 and .leftLowMin < 20 and .progress == 0.167 and .toolCalls == 2 and .lastAction == \"Bash: Run the pricing tests\" and .history.text == \"like 6 past app builds, median 35 min\"' <<<\"\$pj\" >/dev/null && XDG_CACHE_HOME=$PG/cache '$JP' ${PGA[*]} | grep -q '~1[0-9]–50 min left'"
check "jarvis-progress: longer than any past job, it says so and gives no number, the bar stops at 95%; a stopped agent isn't listed" \
  "jq -e '(.running[] | select(.description == \"Fix the login\") | .state == \"long\" and .leftMin == null and .progress == 0.95) and ([.running[] | select(.description == \"Stopped one\")] | length == 0)' <<<\"\$pj\" >/dev/null"
check "jarvis-progress: a running jarvis-agent job counts only its own run's tool calls; with no history of its kind, no estimate" \
  "jq -e '.running[] | select(.source == \"job\") | .description == \"Acme: Write the weekly review\" and .toolCalls == 1 and .lastAction == \"Grep: TODO\" and .state == \"unknown\" and .kind == \"research\"' <<<\"\$pj\" >/dev/null"
check "jarvis-progress bar: the count and the nearest finish, for the bar" \
  "[ \"\$(XDG_CACHE_HOME=$PG/cache '$JP' bar ${PGA[*]})\" = '3 running · next ~50 min' ] && XDG_CACHE_HOME=$PG/cache '$JP' bar --json ${PGA[*]} | jq -e '.count == 3 and .nearestMin == 50' >/dev/null"
check "jarvis-progress history and backtest: per kind with median and p90; the back-test uses only what finished before each job" \
  "XDG_CACHE_HOME=$PG/cache '$JP' history --json ${PGA[*]} | jq -e '.kinds[] | select(.kind == \"build\" and .source == \"subagent\") | .n == 6 and .medianMin == 35 and .p90Min == 55' >/dev/null && XDG_CACHE_HOME=$PG/cache '$JP' backtest --json ${PGA[*]} | jq -e 'has(\"medianAbsErrorMin\") and .jobs == 1 and .medianAbsErrorMin == 10 and .previous.missMin == 30' >/dev/null && [ -s '$PG/cache/jarvis/progress-history.json' ]"
check "jarvis-progress: --help prints the usage and an unknown option exits 2; the Agents tab and the bar panel read it" \
  "'$JP' --help | grep -q 'jarvis-progress bar' && { '$JP' --bogus 2>/dev/null; [ \$? = 2 ]; } && grep -q 'AgentsProgress.qml' '$KIT/modules/desktop/apps/jarvis-chat/src/resources.qrc' && grep -q 'run(\"jarvis-progress\", {\"--json\"}' '$KIT/modules/desktop/apps/jarvis-chat/src/kit.cpp' && grep -q 'jarvis-progress\", \"bar\", \"--json\"' '$KIT/modules/core/home/.config/omarchy/plugins/jarviskit.panel/Panel.qml'"

# What it showed is noted, and scored when the job ends: r1 was given until 60 minutes in and takes 20.
pgrun() { XDG_CACHE_HOME=$PG/cache "$JP" "$@" --projects "$PG/projects" --jobs "$PG/jobs" --no-loop; }
check "jarvis-progress notes what it showed for a running job, once, without its description; --no-log notes nothing" \
  "jq -e '.open[\"subagent:r1\"] | .kind == \"build\" and (.points | length == 1) and .points[0][0] == 10 and .points[0][2] == 60' '$PG/log.json' >/dev/null && ! grep -q 'pricing' '$PG/log.json' && JARVIS_PROGRESS_LOG=$PG/none.json pgrun bar --no-log --now 2026-12-01T10:10:00Z >/dev/null && [ ! -e '$PG/none.json' ]"
pg_agent r1 "Build the pricing page" "10:00" 20 1
for n in 1 2 3 4 5 6; do pgrun bar --now 2026-12-01T10:40:00Z >/dev/null & done; wait   # the bar and the app at once
pgrun bar --now 2026-12-01T10:41:00Z >/dev/null
pa=$(pgrun accuracy --json --now 2026-12-01T10:41:00Z)
check "jarvis-progress accuracy: a finished job is scored once against the time shown, by kind and week, with several processes at once" \
  "jq -e '.n == 1 and .withinPct == 100 and .missMin == 40 and (.weeks | length == 1) and .weeks[0].week == \"2026-11-30\" and .byKind[0].kind == \"build\"' <<<\"\$pa\" >/dev/null && jq -e '(.done | length == 1) and (.open | has(\"subagent:r1\") | not)' '$PG/log.json' >/dev/null && pgrun accuracy --now 2026-12-01T10:41:00Z | grep -q '100% of 1 jobs finished within the time shown' && pgrun --json --now 2026-12-01T10:41:00Z | jq -e '.accuracy.n == 1 and .accuracy.withinPct == 100' >/dev/null"

# The correction: 40 builds that ran 3 times over their estimate move the next one, by half at most; one odd job hardly.
pg_log() {   # pg_log N ACTUAL: N scored builds, each first estimated at 20 minutes
  jq -n --argjson n "$1" --argjson a "$2" --argjson e "$(date -u -d 2026-12-01T09:00:00Z +%s)" \
    '{v: 1, open: {}, done: [range($n) | {source: "subagent", kind: "build", t: $e, points: [[0.2, 20, 20]], min: $a, e: $e}]}'
}
pg_agent r3 "Build the about page" "10:40" 1 0
pg_expected() { pg_log "$1" "$2" > "$PG/log2.json"; JARVIS_PROGRESS_LOG=$PG/log2.json pgrun --json --no-log --now 2026-12-01T10:41:00Z | jq '.running[] | select(.description == "Build the about page") | .expectedMin'; }
e0=$(pg_expected 0 0); e1=$(pg_expected 1 2000); e40=$(pg_expected 40 60); e40s=$(pg_expected 40 1)
check "jarvis-progress corrects itself from its results: up by half at most, down by a third at most, one odd job hardly moves it ($e0, $e1, $e40, $e40s)" \
  "[ $e0 = 55 ] && [ $e1 -le 60 ] && [ $e40 -gt $e1 ] && [ $e40 -le 90 ] && [ $e40s -lt 50 ] && [ $e40s -ge 35 ]"

# Overdue, with past jobs that ran longer still: how much longer such jobs went on for.
i=0; for m in 100 110 130; do i=$((i+1)); pg_agent "l$i" "Build the shop $i" "0$i:00" "$m" 1; done
for i in 7 8 9; do for k in a b c; do pg_agent "s$i$k" "Build the card $i$k" "0$i:00" 12 1; done; done
pg_agent r4 "Build the search page" "10:00" 89 0
check "jarvis-progress: past the time first expected it says longer than usual, and how much longer such jobs took" \
  "pgrun --json --now 2026-12-01T11:30:00Z | jq -e '.running[] | select(.description == \"Build the search page\") | .state == \"long\" and .expectedMin < 90 and .leftMin > 10 and .leftMin <= 45' >/dev/null && pgrun --now 2026-12-01T11:30:00Z | grep -q 'longer than usual, ~.* min more'"

# A message to an agent that had finished is a new job, timed from the message; an agent a usage limit ended is no measure.
pg_agent f1 "Build the footer" "08:00" 12 1
{ printf '{"type":"assistant","timestamp":"2026-12-01T08:12:10Z","message":{"stop_reason":"end_turn","content":[{"type":"text","text":"Done"}]}}\n'
  printf '{"type":"user","timestamp":"2026-12-01T11:20:00Z","origin":{"kind":"coordinator"},"message":{"role":"user","content":"The coordinator sent a message while you were working: one more link"}}\n'
  printf '{"type":"assistant","timestamp":"2026-12-01T11:29:00Z","message":{"content":[{"type":"tool_use","id":"f2","name":"Edit","input":{"file_path":"/w/repo/footer.tsx"}}]}}\n'; } >> "$PP/s1/subagents/agent-f1.jsonl"
printf '{"agentType":"general-purpose","description":"Build the footer"}' > "$PP/s1/subagents/agent-f1.meta.json"
n0=$(pgrun history --json --now 2026-12-01T11:30:00Z | jq '[.kinds[].n] | add')
pg_agent u1 "Build the header" "08:00" 3 1
printf '{"type":"assistant","timestamp":"2026-12-01T08:03:10Z","isApiErrorMessage":true,"message":{"stop_reason":"stop_sequence","content":[{"type":"text","text":"You have hit your limit"}]}}\n' >> "$PP/s1/subagents/agent-u1.jsonl"
check "jarvis-progress: a follow-up is timed from its message, not from the agent's first job; an agent a usage limit ended isn't history" \
  "pgrun --json --now 2026-12-01T11:30:00Z | jq -e '.running[] | select(.description == \"Build the footer\") | .elapsedMin == 10 and .kind == \"followup\" and .toolCalls == 1' >/dev/null && [ \"\$(pgrun history --json --now 2026-12-01T11:30:00Z | jq '[.kinds[].n] | add')\" = '$n0' ]"
unset JARVIS_PROGRESS_LOG

# A long run started straight through jarvis-claude is found by its process; helper calls, loop builds and jobs that
# are listed already are not listed again. A loop build that is over but not yet read by a paused loop isn't running.
cat > "$PG/ps" <<'EOF'
 1-02:03:04 bash /h/.local/bin/jarvis-claude old-report -p --session-id aaaaaaaa-0001 Do it
      25:00 /usr/bin/bash /h/.local/bin/jarvis-claude garden-website -p --session-id aaaaaaaa-0002 --permission-mode x Build it
      25:00 bash /h/.local/bin/jarvis-claude garden-website -p --session-id aaaaaaaa-0002 --permission-mode x Build it
      00:03 bash /h/.local/bin/jarvis-claude voice:look -p What is this
      05:00 bash /h/.local/bin/jarvis-claude loop:build -p --session-id aaaaaaaa-0003 Go
EOF
check "jarvis-progress: a long run started straight through jarvis-claude is listed once, with its time" \
  "pgrun --json --no-log --now 2026-12-01T10:10:00Z | jq -e '[.running[] | select(.source == \"run\")] | length == 2 and (map(select(.description == \"Garden website\" and .elapsedMin == 25)) | length == 1) and (map(select(.description == \"Old report\" and .elapsedMin > 1563)) | length == 1)' >/dev/null"
: > "$PG/ps"
printf '{"jobs":[{"id":"T-1","title":"Over","started":"2026-12-01T09:00:00Z","steps":[{"n":1,"role":"builder","verdict":"running","start":"2026-12-01T09:00:00Z"}]},{"id":"T-2","title":"Going","started":"2026-12-01T10:00:00Z","steps":[{"n":1,"role":"builder","verdict":"running","start":"2026-12-01T10:00:00Z"}]}]}' > "$PG/loop.json"
printf '#!/bin/sh\ncat "%s"\n' "$PG/loop.json" > "$PG/loop-report"; chmod +x "$PG/loop-report"; : > "$PG/loop/T-1.md.rc"
printf '{"runs":{"T-1":{"pid":%s,"result":"%s"},"T-2":{"pid":%s,"result":"%s"}}}' "$$" "$PG/loop/T-1.md" "$$" "$PG/loop/T-2.md" > "$PG/loop/state.json"
check "jarvis-progress: a build that ended while the loop is paused isn't shown as running; one still going is" \
  "XDG_CACHE_HOME=$PG/cache '$JP' --json --no-log --projects '$PG/projects' --jobs '$PG/jobs' --loop-report '$PG/loop-report' --now 2026-12-01T10:10:00Z | jq -e '[.running[] | select(.source == \"loop\") | .id] == [\"T-2\"]' >/dev/null"
unset JARVIS_PROGRESS_PS JARVIS_LOOP_STATE
