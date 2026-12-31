# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): model routing on a Mac. jarvis-models and models.json are installed like the
# other shared scripts and settings (through the Mac launcher; yours is never replaced); with routing on, a simple
# task without tools goes to the model on this Mac, with the environment Claude Code needs, and falls back to Claude
# when nothing answers. `claude` and the local model are the stand-ins of tests/models/ (see tests/models.sh, which
# checks the router itself): nothing reaches Anthropic, Ollama or the network.
# Its own fresh install: by the time this runs, tests/mac.sh has uninstalled its own (section 10).
MOD_H=$H MOD_B=$B MOD_MS=$MS MOD_ST=$ST
H=$T/home-models-mac; B=$H/.local/bin; MS=$H/.local/share/jarvis/mac; ST=$H/.local/state/jarvis
rm -rf "$H"; mkdir -p "$H"
M env JARVIS_TERMINAL_PATH="$MS/shims:$FAKE:/usr/bin" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-models-mac.log" 2>&1
MMF=$T/models-mac; mkdir -p "$MMF/bin"; cp "$KIT/tests/models/claude" "$MMF/bin/claude"; chmod +x "$MMF/bin/claude"
MJM=$H/.config/jarvis/models.json
# on the Mac, with the stand-in claude in front and none of this machine's own ANTHROPIC_* settings
MM() { env -u ANTHROPIC_BASE_URL -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_API_KEY -u ANTHROPIC_MODEL -u ANTHROPIC_DEFAULT_HAIKU_MODEL HOME="$H" JARVIS_OS_OVERRIDE=Darwin FX="$MMF" PATH="$MMF/bin:$FAKE:$PATH" JARVIS_HS="$FAKE/hs" "$@"; }
mmlast() { tail -1 "$MMF/claude.jsonl" | jq -r "$1"; }
mmmodel() { mmlast '. as $c | [range(.args | length) | select($c.args[.] == "--model") | $c.args[. + 1]] | .[0] // ""'; }
check "jarvis-models is installed on a Mac, through the Mac launcher, and only its first line differs from the kit" "[ \"\$(head -1 '$B/jarvis-models')\" = '#!/bin/bash $MS/jrun-py' ] && diff <(tail -n +2 '$B/jarvis-models') <(tail -n +2 '$KIT/modules/core/home/.local/bin/jarvis-models')"
check "models.json is seeded as the kit ships it: routing off, three Claude models, the local one switched off" "cmp -s '$MJM' '$KIT/modules/core/home/.config/jarvis/models.json' && grep -qxF 'file $MJM' '$H/.local/share/jarvis-kit/manifest' && MM '$B/jarvis-models' list --json | jq -e '.routing == \"off\" and (.models | length == 4) and (.models[] | select(.engine == \"local\") | .enabled == false)'"
M "$B/jarvis-kit" doctor > "$T/doctor-models-mac.log" 2>&1
check "doctor on a Mac has the line about models" "grep -A1 'Models' '$T/doctor-models-mac.log' | grep -q 'routing off (every call uses the model its script asks for); no local model switched on'"
: > "$MMF/claude.jsonl"
MM "$B/jarvis-claude" ask -p "What's the capital of Portugal?" --model claude-opus-5-6 --tools "" </dev/null > "$T/models-mac-off.out" 2>&1
check "routing off on a Mac: claude is run exactly as asked" "[ \"\$(cat '$T/models-mac-off.out')\" = ok ] && [ \"\$(mmlast '.args | tojson')\" = '[\"-p\",\"What'\\''s the capital of Portugal?\",\"--model\",\"claude-opus-5-6\",\"--tools\",\"\",\"--strict-mcp-config\",\"--output-format\",\"json\"]' ] && [ \"\$(mmlast .base)\" = '' ] && [ \"\$(tail -1 '$ST/usage.jsonl' | jq -r 'has(\"route\") or has(\"suggest\")')\" = false ]"
python3 "$KIT/tests/models/local-server.py" "$MMF/port" & MMSRV=$!
waitfor "[ -s '$MMF/port' ]"; MMURL="http://127.0.0.1:$(cat "$MMF/port" 2>/dev/null)"
MM "$B/jarvis-models" set routing on >/dev/null 2>&1; MM "$B/jarvis-models" local on --model tiny --url "$MMURL" > "$T/models-mac-local.out" 2>&1
check "local on, on a Mac: the model on this Mac is switched on and answering" "grep -q 'local is on: tiny at $MMURL' '$T/models-mac-local.out' && MM '$B/jarvis-models' list --json | jq -e '.routing == \"on\" and (.models[] | select(.name == \"local\") | .enabled and .available)'"
check "test local passes against a server that speaks the Anthropic Messages API" "MM '$B/jarvis-models' test local | grep -c '✓' | grep -qx 3"
MM "$B/jarvis-claude" ask -p "Resume isto numa frase: correu tudo bem hoje." --tools "" </dev/null >/dev/null 2>&1
check "routing on: a simple task without tools goes to the model on this Mac, with the environment Claude Code needs" "[ \"\$(mmmodel)\" = tiny ] && [ \"\$(mmlast '[.base, .token, .key, .model_env] | join(\"|\")')\" = '$MMURL|local||tiny' ] && [ \"\$(tail -1 '$ST/usage.jsonl' | jq -r '[.route, .engine, .tier, .type] | join(\" \")')\" = 'local local simple summarise' ]"
MM "$B/jarvis-claude" look -p "Read /tmp/shot.png and tell me what the error says" --allowedTools Read </dev/null >/dev/null 2>&1; mm1="$(mmmodel)|$(mmlast .base)"
MM "$B/jarvis-claude" routine -p "Turn this sentence into a recurring job: every Monday chase invoices" --model claude-haiku-5-5 --tools "" </dev/null >/dev/null 2>&1; mm2="$(mmmodel)|$(mmlast .base)"
check "...a call with tools stays on Claude, and a script that names its model (a routine being set up) keeps it" "[ '$mm1' = 'claude-sonnet-5-5|' ] && [ '$mm2' = 'claude-haiku-5-5|' ]"
MM "$B/jarvis-models" rule 'do:routine:*' deep >/dev/null 2>&1
JARVIS_ROUTE_TEXT='Routine "Chase invoices" (every Monday at 09:00): list who has not paid' MM "$B/jarvis-claude" do:routine:chase-invoices-ab12c -p "rules... JOB: list who has not paid" --model claude-opus-5-6 --permission-mode acceptEdits --allowedTools Read </dev/null >/dev/null 2>&1; mm3=$(mmmodel)
JARVIS_ROUTE_TEXT='tidy the Downloads folder' MM "$B/jarvis-claude" do:voice -p "rules... JOB: tidy the Downloads folder" --model claude-opus-5-6 --permission-mode acceptEdits --allowedTools Read </dev/null >/dev/null 2>&1; mm4=$(mmmodel)
check "a rule gives one agent its model (do:routine:* → deep) while other background jobs are judged one by one" "[ '$mm3' = claude-opus-5-6 ] && [ \"\$(tail -2 '$ST/usage.jsonl' | head -1 | jq -r '[.feature, .route] | join(\" \")')\" = 'do:routine:chase-invoices-ab12c deep' ] && [ '$mm4' = claude-sonnet-5-5 ]"
kill "$MMSRV" 2>/dev/null; wait "$MMSRV" 2>/dev/null
MM "$B/jarvis-models" local on --url "$MMURL" > "$T/models-mac-gone.out" 2>&1
MM "$B/jarvis-claude" ask -p "Resume isto numa frase: correu tudo bem hoje." --tools "" </dev/null >/dev/null 2>&1
check "the local model stops answering: the task goes to Claude instead, and local on says how to start Ollama on a Mac" "[ \"\$(mmmodel)\" = claude-haiku-5-5 ] && [ \"\$(mmlast .base)\" = '' ] && grep -q 'Nothing answers at $MMURL yet' '$T/models-mac-gone.out' && grep -q 'brew install ollama' '$T/models-mac-gone.out' && grep -q 'ollama pull tiny' '$T/models-mac-gone.out'"
check "explain answers in words on a Mac too" "MM '$B/jarvis-models' explain 'Porque é que o deploy falha? Investiga e corrige.' | grep -q '^Model: deep: Deep (Claude Opus)'"
# the layer over all your models, on a Mac: other AI tools connected, a plain call handed to one, and Claude's limit
for f in codex gemini agy; do cp "$KIT/tests/models/$f" "$MMF/bin/$f"; chmod +x "$MMF/bin/$f"; done
MM "$B/jarvis-models" local off >/dev/null 2>&1; MM "$B/jarvis-models" connect --all > "$T/models-mac-connect.out" 2>&1
check "connect --all on a Mac: the command-line tools found are connected, each with what it takes" "grep -q 'codex is connected: ChatGPT (Codex)' '$T/models-mac-connect.out' && MM '$B/jarvis-models' list --json | jq -e '[.models[] | select(.engine == \"codex\" or .engine == \"gemini\" or .engine == \"agy\") | .available] | length == 4 and all' >/dev/null"
mmc0=$(wc -l < "$MMF/claude.jsonl"); mmout=$(MM "$B/jarvis-claude" ask -p "Resume isto numa frase: correu tudo bem hoje." --tools "" </dev/null 2>/dev/null)
check "a call that only needs an answer goes to the tool that takes it (a summary: Gemini), and claude isn't started" "[ \"\$mmout\" = 'gemini: Resume isto numa frase: correu tudo bem hoje.' ] && [ \"\$(wc -l < '$MMF/claude.jsonl')\" = '$mmc0' ] && [ \"\$(tail -1 '$ST/usage.jsonl' | jq -r '[.route, .engine, .cost] | join(\" \")')\" = 'gemini-flash gemini 0' ]"
jq -cn --argjson u "$(( $(date +%s) + 3600 ))" '{until: $u, reason: "limit"}' > "$ST/limited"
mmout=$(MM "$B/jarvis-claude" ask -p "Explain what this function does: def f(x): return x*2" --model claude-haiku-5-5 --tools "" </dev/null 2>/dev/null); mmrc=$?
MM "$B/jarvis-claude" do:voice -p "rules... JOB: tidy the Downloads folder" --model claude-opus-5-6 --permission-mode acceptEdits --allowedTools Read </dev/null >/dev/null 2>&1; mmrc2=$?
rm -f "$ST/limited"
check "Claude at its limit on a Mac: a question goes to another model (ChatGPT) instead of waiting; a job with tools still waits" "[ $mmrc = 0 ] && [ \"\$mmout\" = 'codex: Explain what this function does: def f(x): return x*2' ] && [ $mmrc2 = 75 ] && [ \"\$(wc -l < '$MMF/claude.jsonl')\" = '$mmc0' ]"
check "ask and savings on a Mac" "[ \"\$(MM '$B/jarvis-models' ask --model agy 'Olá' </dev/null 2>/dev/null)\" = 'agy: Olá' ] && MM '$B/jarvis-models' savings | grep -Eq '^  [0-9]+ never touched Claude:'"
for n in codex gemini-flash gemini-pro agy; do MM "$B/jarvis-models" disconnect "$n" >/dev/null 2>&1; done
# jarvis-kit setup-local: Ollama, a model, connected and measured, in one command (a stand-in ollama and server:
# nothing is installed, downloaded or started on this machine)
printf '#!/bin/sh\necho "$OLLAMA_HOST $*" >> "%s/ollama.log"\n' "$MMF" > "$MMF/bin/ollama-standin"; chmod +x "$MMF/bin/ollama-standin"
LOCAL_SERVER_OLLAMA=1 python3 "$KIT/tests/models/local-server.py" "$MMF/port-ollama" & MMOLL=$!
waitfor "[ -s '$MMF/port-ollama' ]"; MMOURL="http://127.0.0.1:$(cat "$MMF/port-ollama" 2>/dev/null)"
cp "$MJM" "$T/models-mac-before-local.json"
MM env JARVIS_OLLAMA="$MMF/bin/ollama-standin" "$B/jarvis-kit" setup-local --url "$MMOURL" --model small:1b --dry-run > "$T/setup-local-dry.out" 2>&1
check "setup-local --dry-run says what it would do and changes nothing" "grep -q 'pull small:1b' '$T/setup-local-dry.out' && grep -q 'connect it to Jarvis' '$T/setup-local-dry.out' && cmp -s '$MJM' '$T/models-mac-before-local.json' && [ ! -e '$MMF/ollama.log' ]"
MM "$B/jarvis-models" set routing off >/dev/null 2>&1
MM env JARVIS_OLLAMA="$MMF/bin/ollama-standin" "$B/jarvis-kit" setup-local --url "$MMOURL" --model small:1b > "$T/setup-local.out" 2>&1
check "setup-local downloads the model and makes jarvis-local from it, on the server it was given" "grep -qx '$MMOURL pull small:1b' '$MMF/ollama.log' && grep -q '^$MMOURL create jarvis-local -f ' '$MMF/ollama.log'"
check "...connects it both ways: spoken to directly with thinking off, and answers-only in Jarvis Chat" "jq -e '.models.ollama.engine == \"api\" and .models.ollama.model == \"jarvis-local\" and .models.ollama.body.reasoning_effort == \"none\" and .models.local.model == \"jarvis-local\" and .models.local.enabled == true and .models.local.chat == \"plain\" and .models.local.env.MAX_THINKING_TOKENS == \"0\" and (.models.local.env.CLAUDE_CODE_EXTRA_BODY | fromjson | .thinking.type) == \"disabled\" and .local_rule.tiers == []' '$MJM' >/dev/null"
check "...says how fast it is here, and leaves routing for you to switch on" "grep -q 'about 25 tokens a second' '$T/setup-local.out' && grep -q 'jarvis-models set routing on' '$T/setup-local.out' && jq -e '.routing == \"off\"' '$MJM' >/dev/null"
check "...a chat that picks it is told it only answers (plain)" "echo 2x5 | MM '$B/jarvis-models' route --json --feature chat --tools some --asked local | jq -e '.name == \"local\" and .plain == true' >/dev/null"
MM env JARVIS_OLLAMA="$MMF/bin/ollama-standin" "$B/jarvis-kit" setup-local --url "$MMOURL" --model small:1b --routing > "$T/setup-local-routing.out" 2>&1
check "setup-local --routing switches the router on: a plain simple question goes to this computer, a spoken one stays on Claude" "jq -e '.routing == \"on\" and .features[\"voice:*\"] == \"fast\"' '$MJM' >/dev/null && echo 'What is churn?' | MM '$B/jarvis-models' route --json --feature ask --tools none --runs all | jq -e '.name == \"ollama\" and .run == \"direct\"' >/dev/null && echo 'What is churn?' | MM '$B/jarvis-models' route --json --feature voice:key --tools none --runs all | jq -e '.name == \"fast\"' >/dev/null"
check "...and sends the text-only calls (brief read aloud, day wrap, where was I, tips, daily question) to it" "jq -e '[.features[\"brief-say\",\"eod\",\"whereami\",\"insights\",\"interview\"]] | all(. == \"ollama\")' '$MJM' >/dev/null"
MM "$B/jarvis-models" rule eod fast >/dev/null 2>&1
MM env JARVIS_OLLAMA="$MMF/bin/ollama-standin" "$B/jarvis-kit" setup-local --url "$MMOURL" --model small:1b --routing > /dev/null 2>&1
check "...but keeps a rule you set yourself for one of them" "jq -e '.features.eod == \"fast\" and .features.whereami == \"ollama\"' '$MJM' >/dev/null"
kill "$MMOLL" 2>/dev/null
# a size it picked that is slow here (it doesn't fit beside what is open) steps down, and is measured again
LOCAL_SERVER_OLLAMA=1 LOCAL_SERVER_SLOW_FIRST=1 python3 "$KIT/tests/models/local-server.py" "$MMF/port-ollama2" & MMOLL=$!
waitfor "[ -s '$MMF/port-ollama2' ]"; MMOURL2="http://127.0.0.1:$(cat "$MMF/port-ollama2" 2>/dev/null)"; : > "$MMF/ollama.log"
MM env JARVIS_OLLAMA="$MMF/bin/ollama-standin" JARVIS_TEST_MEM_GB=16 JARVIS_LOCAL_MODEL= "$B/jarvis-kit" setup-local --url "$MMOURL2" > "$T/setup-local-step.out" 2>&1
check "setup-local: the 9B it picked for 16 GB is slow here, so it takes the 4B and measures that" "grep -qx '$MMOURL2 pull qwen3.5:9b' '$MMF/ollama.log' && grep -qx '$MMOURL2 pull qwen3.5:4b' '$MMF/ollama.log' && grep -q 'trying qwen3.5:4b' '$T/setup-local-step.out' && grep -q 'about 25 tokens a second' '$T/setup-local-step.out'"
: > "$MMF/ollama.log"; kill "$MMOLL" 2>/dev/null
LOCAL_SERVER_OLLAMA=1 LOCAL_SERVER_SLOW_FIRST=1 python3 "$KIT/tests/models/local-server.py" "$MMF/port-ollama3" & MMOLL=$!
waitfor "[ -s '$MMF/port-ollama3' ]"; MMOURL3="http://127.0.0.1:$(cat "$MMF/port-ollama3" 2>/dev/null)"
MM env JARVIS_OLLAMA="$MMF/bin/ollama-standin" "$B/jarvis-kit" setup-local --url "$MMOURL3" --model qwen3.5:9b > "$T/setup-local-mine.out" 2>&1
check "...but a model you named stays, with a warning" "! grep -q 'pull qwen3.5:4b' '$MMF/ollama.log' && grep -q 'which is slow' '$T/setup-local-mine.out'"
for f in brief-say eod whereami insights interview; do MM "$B/jarvis-models" rule "$f" none >/dev/null 2>&1; done
kill "$MMOLL" 2>/dev/null
MM "$B/jarvis-models" disconnect ollama >/dev/null 2>&1; MM "$B/jarvis-models" rule 'voice:*' none >/dev/null 2>&1
MM "$B/jarvis-models" local on --model tiny --url "$MMURL" >/dev/null 2>&1
# your models.json is yours: installing again (an update does) leaves it alone
MM "$B/jarvis-models" rule 'eod*' fast >/dev/null 2>&1
cp "$MJM" "$T/models-mac-mine.json"
M env JARVIS_TERMINAL_PATH="$MS/shims:$FAKE:/usr/bin" "$KIT/install.sh" --yes --no-setup-voice --name Sam > "$T/install-models-mac2.log" 2>&1
check "installing again on a Mac never replaces your models.json" "cmp -s '$MJM' '$T/models-mac-mine.json' && jq -e '.routing == \"on\" and .features[\"eod*\"] == \"fast\" and .features[\"do:routine:*\"] == \"deep\" and .models.local.model == \"tiny\"' '$MJM'"
H=$MOD_H B=$MOD_B MS=$MOD_MS ST=$MOD_ST
