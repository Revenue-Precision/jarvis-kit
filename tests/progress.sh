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
# six finished app builds: 10, 20, 30, 40, 50 and 60 minutes (median 35, p90 55); 10 minutes in, the five that ran
# longer have a median of 40, so 30 minutes left
i=0; for m in 10 20 30 40 50 60; do i=$((i+1)); pg_agent "b$i" "Build the page $i" "0$i:00" "$m" 1; done
pg_agent r1 "Build the pricing page" "10:00" 9 0 "Run the pricing tests"   # 10 minutes in at 10:10
pg_agent r2 "Fix the login" "09:00" 69 0                                    # 70 minutes in: longer than the history
pg_agent q1 "Stopped one" "10:00" 5 0; sed -i 's/}$/,"stoppedByUser":true}/' "$PP/s1/subagents/agent-q1.meta.json"
# a running jarvis-agent job (this shell's pid is its process) and a finished one that never got going (12 s)
printf '{"id":"0101-100000-acme","task":"Acme: Write the weekly review","status":"running","started":"2026-12-01T10:05:00Z","pid":%s,"session":"sess-1"}' "$$" > "$PG/jobs/0101-100000-acme/job.json"
printf '{"id":"0101-090000-acme","task":"Acme: Build it","status":"done","started":"2026-12-01T09:00:00Z","finished":"2026-12-01T09:00:12Z"}' > "$PG/jobs/0101-090000-acme/job.json"
{ printf '{"type":"assistant","timestamp":"2026-11-20T10:00:00Z","message":{"content":[{"type":"tool_use","id":"old","name":"Bash","input":{"description":"An older run"}}]}}\n'
  printf '{"type":"user","timestamp":"2026-12-01T10:05:01Z","message":{"content":"go"}}\n'
  printf '{"type":"assistant","timestamp":"2026-12-01T10:06:00Z","message":{"content":[{"type":"tool_use","id":"n1","name":"Grep","input":{"pattern":"TODO"}}]}}\n'; } > "$PP/sess-1.jsonl"
PGA=(--projects "$PG/projects" --jobs "$PG/jobs" --no-loop --now 2026-12-01T10:10:00Z)
pj=$(XDG_CACHE_HOME=$PG/cache "$JP" --json "${PGA[@]}" 2>&1)
check "jarvis-progress: a running agent's estimate is the median of past jobs of its kind, said with the history it used" \
  "jq -e '.running[] | select(.description == \"Build the pricing page\") | .kind == \"build\" and .elapsedMin == 10 and .leftMin == 30 and .progress == 0.25 and .toolCalls == 2 and .lastAction == \"Bash: Run the pricing tests\" and .history.text == \"like 6 past app builds, median 35 min\"' <<<\"\$pj\" >/dev/null"
check "jarvis-progress: past the 90th percentile it says running long (no number), the bar stops at 95%; a stopped agent isn't listed" \
  "jq -e '(.running[] | select(.description == \"Fix the login\") | .state == \"long\" and .leftMin == null and .progress == 0.95) and ([.running[] | select(.description == \"Stopped one\")] | length == 0)' <<<\"\$pj\" >/dev/null"
check "jarvis-progress: a running jarvis-agent job counts only its own run's tool calls; with no history of its kind, no estimate" \
  "jq -e '.running[] | select(.source == \"job\") | .description == \"Acme: Write the weekly review\" and .toolCalls == 1 and .lastAction == \"Grep: TODO\" and .state == \"unknown\" and .kind == \"research\"' <<<\"\$pj\" >/dev/null"
check "jarvis-progress bar: the count and the nearest finish, for the bar" \
  "[ \"\$(XDG_CACHE_HOME=$PG/cache '$JP' bar ${PGA[*]})\" = '3 running · next ~30 min' ] && XDG_CACHE_HOME=$PG/cache '$JP' bar --json ${PGA[*]} | jq -e '.count == 3 and .nearestMin == 30' >/dev/null"
check "jarvis-progress history and backtest: per kind with median and p90; the back-test uses only what finished before each job" \
  "XDG_CACHE_HOME=$PG/cache '$JP' history --json ${PGA[*]} | jq -e '.kinds[] | select(.kind == \"build\" and .source == \"subagent\") | .n == 6 and .medianMin == 35 and .p90Min == 55' >/dev/null && XDG_CACHE_HOME=$PG/cache '$JP' backtest --json ${PGA[*]} | jq -e 'has(\"medianAbsErrorMin\") and .jobs == 1' >/dev/null && [ -s '$PG/cache/jarvis/progress-history.json' ]"
check "jarvis-progress: --help prints the usage and an unknown option exits 2; the Agents tab and the bar panel read it" \
  "'$JP' --help | grep -q 'jarvis-progress bar' && { '$JP' --bogus 2>/dev/null; [ \$? = 2 ]; } && grep -q 'AgentsProgress.qml' '$KIT/modules/desktop/apps/jarvis-chat/src/resources.qrc' && grep -q 'run(\"jarvis-progress\", {\"--json\"}' '$KIT/modules/desktop/apps/jarvis-chat/src/kit.cpp' && grep -q 'jarvis-progress\", \"bar\", \"--json\"' '$KIT/modules/core/home/.config/omarchy/plugins/jarviskit.panel/Panel.qml'"
