# shellcheck shell=bash
# tests/models.sh — sourced by tests/run.sh (uses its check, $KIT, $T, $H1: the core install of section 2).
# Model routing: jarvis-models (the list of models, how a task is judged, which model it gets) and jarvis-claude with
# routing off, suggesting and on. `claude` is a stand-in that writes down its arguments, its input and the environment
# a local model needs; the "local model" is a small web server on a spare port of this computer that answers the two
# things jarvis-models asks a real one (which models, one message). Nothing here reaches Anthropic, Ollama or the network.
HR=$T/home-models; MB=$HR/.local/bin; MFX=$T/models-fx; MU=$HR/.local/state/jarvis/usage.jsonl; MJF=$HR/.config/jarvis/models.json
mkdir -p "$MB" "$HR/.config/jarvis" "$MFX/bin"
for f in jarvis-models jarvis-claude jarvis-stats jarvis-do jarvis-log; do cp "$KIT/modules/core/home/.local/bin/$f" "$MB/"; done
cp "$KIT/tests/models/claude" "$MFX/bin/claude"; cp "$KIT/tests/models/local-server.py" "$MFX/server.py"   # the stand-ins
printf '#!/bin/sh\nexit 0\n' > "$MFX/bin/agy"   # a stand-in for another engine's command (only looked for on PATH)
chmod +x "$MFX/bin/claude" "$MFX/bin/agy"
# (whatever ANTHROPIC_* this machine has set is taken out first: the checks look at what jarvis-claude adds)
MR() { env -u ANTHROPIC_BASE_URL -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_API_KEY -u ANTHROPIC_MODEL -u ANTHROPIC_DEFAULT_HAIKU_MODEL HOME="$HR" FX="$MFX" PATH="$MFX/bin:$PATH" "$@"; }
JM() { MR "$MB/jarvis-models" "$@"; }
JC() { MR "$MB/jarvis-claude" "$@"; }
mlast() { tail -1 "$MFX/claude.jsonl" | jq -r "$1"; }                      # of the last call the stand-in got
mmodel() { mlast '. as $c | [range(.args | length) | select($c.args[.] == "--model") | $c.args[. + 1]] | .[0] // ""'; }
mulast() { tail -1 "$MU" | jq -r "$1"; }                                   # of the last usage line
mroute() { printf '%s' "$1" | JM route --json "${@:2}"; }                  # mroute PROMPT [options]
mset() { cp "$KIT/modules/core/home/.config/jarvis/models.json" "$MJF"; rm -f "$HR/.local/state/jarvis/models-reach.json"; for m in "$@"; do JM $m >/dev/null; done; }
OLDKEYS='["cache_read","cache_write","cost","feature","in","model","ms","ok","out","ts"]'
# --strict-mcp-config: a call without tools gets no MCP servers (their definitions alone can be over the limit)
ASIS='["-p","hello there","--model","claude-opus-5-6","--tools","","--strict-mcp-config","--output-format","json"]'

# ---- what is installed, and the kit's defaults
check "core installs jarvis-models and seeds models.json with routing off" "[ -x '$H1/.local/bin/jarvis-models' ] && [ \"\$(jq -r .routing '$H1/.config/jarvis/models.json')\" = off ] && grep -qxF 'file $H1/.config/jarvis/models.json' '$H1/.local/share/jarvis-kit/manifest'"
JM list --json > "$T/models-none.json"; mset; JM list --json > "$T/models-list.json"
check "the shipped models.json says what the script's own defaults say (with no file, the same list)" "diff <(jq -S 'del(.file)' '$T/models-none.json') <(jq -S 'del(.file)' '$T/models-list.json')"
check "list --json: routing off; fast, balanced and deep are Claude Haiku, Sonnet and Opus; one local model, switched off" "jq -e '.routing == \"off\" and ([.models[] | [.name, .engine, .model] | join(\" \")] | contains([\"fast claude claude-haiku-5-5\", \"balanced claude claude-sonnet-5-5\", \"deep claude claude-opus-5-6\"])) and (.models[] | select(.name == \"local\") | .engine == \"local\" and .model == \"qwen3-coder\" and .url == \"http://localhost:11434\" and .enabled == false and .available == false) and .table.default == {simple: \"fast\", standard: \"balanced\", complex: \"deep\"}' '$T/models-list.json' >/dev/null"
check "...every model has the keys Jarvis Chat reads" "jq -e '[.models[] | has(\"name\") and has(\"label\") and has(\"engine\") and has(\"model\") and has(\"enabled\") and has(\"available\")] | all' '$T/models-list.json' >/dev/null"
check "list in words names the models, the table and the file" "JM list | grep -q 'Routing is off' && JM list | grep -Eq '^  deep +claude +claude-opus-5-6 +ready' && JM list | grep -q 'models.json'"
HOME=$H1 "$H1/.local/bin/jarvis-models" set routing suggest >/dev/null
HOME=$H1 ./install.sh --modules core --yes --no-systemd --no-plugins --name Sam --voice af_heart > "$T/core-models-again.log" 2>&1
check "installing again never replaces your models.json" "[ \"\$(jq -r .routing '$H1/.config/jarvis/models.json')\" = suggest ]"
HOME=$H1 "$H1/.local/bin/jarvis-kit" doctor > "$T/models-doctor.log" 2>&1
check "doctor has one line about models" "grep -A1 'Models' '$T/models-doctor.log' | grep -q 'routing suggests only; no local model switched on'"
HOME=$H1 "$H1/.local/bin/jarvis-models" set routing off >/dev/null

# ---- routing off (as shipped): claude is run exactly as asked
rm -f "$MJF" "$MB/jarvis-models.away"; mv "$MB/jarvis-models" "$MB/jarvis-models.away"; : > "$MFX/claude.jsonl"
out=$(JC t-none -p "hello there" --model claude-opus-5-6 --tools "" </dev/null); a0=$(mlast '.args | tojson'); k0=$(mulast 'keys | tojson')
mv "$MB/jarvis-models.away" "$MB/jarvis-models"; mset
out1=$(JC t-off -p "hello there" --model claude-opus-5-6 --tools "" </dev/null); a1=$(mlast '.args | tojson'); k1=$(mulast 'keys | tojson')
check "without jarvis-models: the arguments are the caller's, and the usage line has the keys it always had" "[ \"\$out\" = ok ] && [ '$a0' = '$ASIS' ] && [ '$k0' = '$OLDKEYS' ]"
check "routing off: the same arguments, the same usage keys, nothing in claude's environment" "[ \"\$out1\" = ok ] && [ '$a1' = '$a0' ] && [ '$k1' = '$OLDKEYS' ] && [ \"\$(mlast '[.base, .token, .key, .model_env] | join(\"|\")')\" = '||unset|' ]"
printf 'line one\n  line two\n\n' > "$T/models-stdin.txt"
JC t-off -p --model sonnet < "$T/models-stdin.txt" >/dev/null
check "...and what comes in on stdin reaches claude unchanged" "[ \"\$(mlast .stdin)\" = \"\$(cat '$T/models-stdin.txt')\" ] && [ \"\$(mlast '.args | tojson')\" = '[\"-p\",\"--model\",\"sonnet\",\"--output-format\",\"json\"]' ]"
JARVIS_ROUTE_TEXT="the job" JC t-off -p hi --model sonnet </dev/null >/dev/null
check "...the router's hint (JARVIS_ROUTE_TEXT) never reaches claude" "[ \"\$(mlast .route_text)\" = unset ]"

# ---- suggest: nothing changes, the usage line says what it would have picked
mset "set routing suggest" "rule t-* auto"
JC t-sug -p "What's the capital of Portugal?" --model claude-opus-5-6 --tools "" </dev/null >/dev/null
check "suggest: claude runs as asked; the usage line adds suggest, suggest_model, tier and type" "[ \"\$(mmodel)\" = claude-opus-5-6 ] && [ \"\$(mulast '[.suggest, .suggest_model, .tier, .type, .ok] | join(\" \")')\" = 'fast claude-haiku-5-5 simple chat true' ] && [ \"\$(mulast 'has(\"route\") or has(\"routed_from\")')\" = false ]"

# ---- on: calls that name no model are judged, in English and in Portuguese
mset "set routing on"
mjudge() { JC "$1" -p "$2" --tools "" </dev/null >/dev/null; echo "$(mmodel) $(mulast '[.route, .tier, .type] | join(" ")')"; }
check "on, English: a short question goes to the fast model" "[ \"\$(mjudge ask \"What's the capital of Portugal?\")\" = 'claude-haiku-5-5 fast simple chat' ]"
check "on, English: a task with one heavy word goes to the balanced model" "[ \"\$(mjudge ask 'Plan my week around the three client meetings')\" = 'claude-sonnet-5-5 balanced standard chat' ]"
check "on, English: a refactor with a design goes to the deep model" "[ \"\$(mjudge ask 'Refactor the billing module to separate invoice generation from tax calculation, and design the new interfaces')\" = 'claude-opus-5-6 deep complex code' ]"
check "on, Portuguese: a two-sentence summary goes to the fast model" "[ \"\$(mjudge ask 'Resume este email em duas frases: Olá, a reunião passou para sexta às 10h.')\" = 'claude-haiku-5-5 fast simple summarise' ]"
check "on, Portuguese: a proposal to write from notes goes to the balanced model" "[ \"\$(mjudge ask 'Escreve uma proposta para o cliente novo com âmbito, prazos e preços, com base nestas notas: o cliente quer um site novo com loja online, integração com o sistema de faturação que já usa, formação para a equipa de três pessoas e manutenção mensal durante o primeiro ano; o orçamento ronda os quinze mil euros e gostava de arrancar em janeiro, com uma primeira versão pronta antes da feira de março, e pediu duas opções de preço para comparar com a outra agência que já lhe enviou a proposta dela.')\" = 'claude-sonnet-5-5 balanced standard write' ]"
check "on, Portuguese: why it fails, investigate and fix goes to the deep model" "[ \"\$(mjudge ask 'Porque é que o deploy falha? Investiga e corrige.')\" = 'claude-opus-5-6 deep complex code' ]"
check "...a routed call that named no model: --model is added, and the usage line says what was picked (routed_from is empty)" "[ \"\$(mlast '.args | tojson')\" = '[\"-p\",\"Porque é que o deploy falha? Investiga e corrige.\",\"--tools\",\"\",\"--model\",\"claude-opus-5-6\",\"--strict-mcp-config\",\"--output-format\",\"json\"]' ] && [ \"\$(mulast '[.route, .routed_model, .routed_from, .engine, .model] | join(\"|\")')\" = 'deep|claude-opus-5-6||claude|claude-opus-5-6' ]"
printf 'Refactor the billing module and design the new interfaces.\n' | JC ask -p --tools "" >/dev/null
check "the prompt on stdin is judged too, and still reaches claude unchanged" "[ \"\$(mmodel)\" = claude-opus-5-6 ] && [ \"\$(mlast .stdin)\" = 'Refactor the billing module and design the new interfaces.' ]"
JC eod -p "What's the capital of Portugal?" --model claude-opus-5-6 --tools "" </dev/null >/dev/null
check "on: a script that names a model keeps it when no rule covers it (the arguments are untouched)" "[ \"\$(mlast '.args | tojson')\" = '[\"-p\",\"What'\\''s the capital of Portugal?\",\"--model\",\"claude-opus-5-6\",\"--tools\",\"\",\"--strict-mcp-config\",\"--output-format\",\"json\"]' ] && [ \"\$(mulast '[.route, .tier, has(\"routed_from\")] | join(\" \")')\" = 'deep simple false' ]"
JM rule 'eod*' fast >/dev/null
JC eod -p "Wrap up my day: what got done, what is still open, what is first tomorrow" --model claude-opus-5-6 --tools "" </dev/null >/dev/null
check "a feature rule sends those calls to the model it names, in place" "[ \"\$(mlast '.args[2:4] | tojson')\" = '[\"--model\",\"claude-haiku-5-5\"]' ] && [ \"\$(mulast '[.route, .routed_from] | join(\" \")')\" = 'fast claude-opus-5-6' ] && JM rule | grep -qx 'eod\\*	fast'"
JC eod -p "hi" --model=claude-opus-5-6 --tools "" </dev/null >/dev/null
check "...also when the model was given as --model=NAME" "[ \"\$(mlast '.args[2]')\" = '--model=claude-haiku-5-5' ]"
JM rule 'eod*' none >/dev/null; JM rule 'brief*' auto >/dev/null
JC brief-say -p "Resume isto numa frase: correu tudo bem hoje." --model claude-opus-5-6 --tools "" </dev/null >/dev/null
check "a rule can say auto: those calls are judged one by one (rule ... none drops a rule)" "[ \"\$(mmodel)\" = claude-haiku-5-5 ] && ! JM rule | grep -q '^eod'"
check "a rule for a model that doesn't exist is refused, in plain words" "! JM rule 'x*' turbo 2>'$T/models-rule.err' && grep -q \"There's no model called turbo\" '$T/models-rule.err'"
JM set override on >/dev/null
JC whereami -p "What's the capital of Portugal?" --model claude-opus-5-6 --tools "" </dev/null >/dev/null; mo1=$(mmodel)
JC agent:shop -p "What's the capital of Portugal?" --model claude-opus-5-6 --tools "" </dev/null >/dev/null; mo2=$(mmodel)
JC agent:shop -p "Refactor the importer and design the new schema" --model claude-haiku-5-5 --tools "" </dev/null >/dev/null; mo3=$(mmodel)
check "override on: every call is judged; a pinned feature never gets less than its script asks for (more is fine)" "[ '$mo1' = claude-haiku-5-5 ] && [ '$mo2' = claude-opus-5-6 ] && [ '$mo3' = claude-opus-5-6 ]"
JM set override off >/dev/null
JC ask -p "What's the capital of Portugal?" --resume 123e4567-e89b-12d3-a456-426614174000 </dev/null >/dev/null
check "a call with tools and one that resumes a conversation stay on Claude" "[ \"\$(mmodel)\" = claude-haiku-5-5 ] && [ \"\$(mlast .base)\" = '' ]"
JARVIS_NO_ROUTE=1 JC ask -p "Refactor everything and design it again" --tools "" </dev/null >/dev/null
check "JARVIS_NO_ROUTE=1: exactly as asked, whatever models.json says" "[ \"\$(mlast '.args | tojson')\" = '[\"-p\",\"Refactor everything and design it again\",\"--tools\",\"\",\"--strict-mcp-config\",\"--output-format\",\"json\"]' ] && [ \"\$(mulast 'keys | tojson')\" = '$OLDKEYS' ]"

# ---- route: the answer Jarvis Chat reads, and it never fails its caller
mroute "What's the capital of Portugal?" --tools none > "$T/models-route.json"
check "route --json has every key, and names the engine as list does" "jq -e 'has(\"name\") and has(\"label\") and has(\"engine\") and has(\"model\") and has(\"env\") and has(\"type\") and has(\"tier\") and has(\"why\") and has(\"asked\") and has(\"changed\") and .name == \"fast\" and .engine == \"claude\" and .model == \"claude-haiku-5-5\" and .env == {} and .type == \"chat\" and .tier == \"simple\" and .asked == \"\" and .changed == true' '$T/models-route.json' >/dev/null && [ \"\$(jq -r .engine '$T/models-route.json')\" = \"\$(jq -r '.models[] | select(.name == \"fast\") | .engine' '$T/models-list.json')\" ]"
check "route: sonnet, opus and haiku are understood as the models you list (no change when the pick is the same)" "[ \"\$(mroute 'Plan my week around the three client meetings' --asked sonnet --feature brief | jq -r '[.name, .changed] | join(\" \")')\" = 'balanced false' ]"
check "explain says it in words: the model, the task, why, and that routing is off when it is" "JM explain 'Resume este email em duas frases: está tudo bem.' | grep -q '^Model: fast: Fast (Claude Haiku) \\[claude-haiku-5-5\\]' && JM explain 'Resume este email em duas frases: está tudo bem.' | grep -q '^Task:  summarise, simple' && JM explain 'open Safari' | grep -q '^Why:   simple ops task' && (mset; JM explain hi | grep -q 'Routing is off')"
mset "set routing on"; echo '{"routing": "on", "models": ' > "$MJF"
mroute "Refactor it all" --asked claude-opus-5-6 --feature x > "$T/models-broken.json"; rc=$?
check "a models.json that can't be read: route still exits 0 with the model asked for, unchanged, and says why" "[ $rc = 0 ] && jq -e '.model == \"claude-opus-5-6\" and .changed == false and .env == {} and (.why | test(\"models.json can.t be read\"))' '$T/models-broken.json' >/dev/null"
: > "$MFX/claude.jsonl"; JC ask -p "hello there" --model claude-opus-5-6 --tools "" </dev/null >/dev/null
check "...and jarvis-claude runs claude exactly as asked" "[ \"\$(mlast '.args | tojson')\" = '$ASIS' ] && [ \"\$(mulast 'keys | tojson')\" = '$OLDKEYS' ]"
check "...list says what is wrong and shows the kit's defaults; set refuses to write over it" "JM list --json | jq -e '.routing == \"off\" and (.error | test(\"can.t be read\")) and (.models | length == 4)' >/dev/null && ! JM set routing on 2>'$T/models-set.err' && grep -q 'Fix it, or move it away' '$T/models-set.err' && grep -q '\"routing\": \"on\", \"models\": \$' '$MJF'"
mset "set routing on"
check "route with a prompt file that isn't there, or options it doesn't know: exit 0 and the model asked for" "[ \"\$(JM route --json --asked claude-opus-5-6 --prompt-file '$T/nope.txt' --what ever </dev/null | jq -r '[.model, .changed] | join(\" \")')\" = 'claude-opus-5-6 false' ]"
t0=$(date +%s%N); for _ in 1 2 3 4 5; do mroute "What's the capital of Portugal?" --tools none >/dev/null; done; mms=$(( ($(date +%s%N) - t0) / 5000000 ))
check "route is quick (${mms} ms a call here; the aim is under 150, the check allows a busy machine 600)" "[ $mms -lt 600 ]"

# ---- a model on this computer
python3 "$MFX/server.py" "$MFX/port" & MSRV=$!
for _ in $(seq 50); do [ -s "$MFX/port" ] && break; sleep 0.1; done; MPORT=$(cat "$MFX/port" 2>/dev/null); MURL="http://127.0.0.1:$MPORT"
mset "set routing on"; JM local on --model tiny --url "$MURL" > "$T/models-local-on.txt" 2>&1
check "local on writes the model and its address, and says something answers there" "jq -e '.models.local | .enabled == true and .model == \"tiny\" and .url == \"$MURL\"' '$MJF' >/dev/null && grep -q 'local is on: tiny at $MURL' '$T/models-local-on.txt' && grep -q 'Something answers there' '$T/models-local-on.txt'"
check "list: the local model is switched on and answering" "JM list --json | jq -e '.models[] | select(.name == \"local\") | .enabled and .available and .engine == \"local\"' >/dev/null"
JM test local > "$T/models-test.txt" 2>&1; rc=$?
check "test local: the server answers, has the model, and talks the way Claude Code needs" "[ $rc = 0 ] && [ \"\$(grep -c '✓' '$T/models-test.txt')\" = 3 ]"
JC ask -p "What's the capital of Portugal?" --tools "" </dev/null >/dev/null
check "a simple task without tools goes to the local model: --model, and the environment Claude Code needs, for that call" "[ \"\$(mmodel)\" = tiny ] && [ \"\$(mlast '[.base, .token, .key, .model_env, .haiku_env] | join(\"|\")')\" = '$MURL|local||tiny|tiny' ] && [ \"\$(mulast '[.route, .engine, .routed_model, .tier] | join(\" \")')\" = 'local local tiny simple' ]"
mroute "What's the capital of Portugal?" --tools none > "$T/models-route-local.json"
check "route --json for a local pick: engine local, its address, and env with all Claude Code needs" "jq -e '.name == \"local\" and .engine == \"local\" and .model == \"tiny\" and .url == \"$MURL\" and .env.ANTHROPIC_BASE_URL == \"$MURL\" and .env.ANTHROPIC_AUTH_TOKEN == \"local\" and .env.ANTHROPIC_API_KEY == \"\" and .env.ANTHROPIC_MODEL == \"tiny\" and .env.ANTHROPIC_DEFAULT_HAIKU_MODEL == \"tiny\"' '$T/models-route-local.json' >/dev/null"
JC ask -p "What's the capital of Portugal?" </dev/null >/dev/null; ml1="$(mmodel)|$(mlast .base)"
JC ask -p "What's the capital of Portugal?" --tools "" --allowedTools mcp__claude_ai_Gmail__search_threads </dev/null >/dev/null; ml2="$(mmodel)|$(mlast .base)"
JC ask -p "Refactor the billing module and design the new interfaces" --tools "" </dev/null >/dev/null; ml3="$(mmodel)|$(mlast .base)"
JC ask -p "What is in the screenshot at /tmp/shot.png?" --tools "" </dev/null >/dev/null; ml4="$(mmodel)|$(mlast .base)"
check "...but not a call that may use tools or a connector, has something attached, or is heavy work: those stay on Claude" "[ '$ml1' = 'claude-haiku-5-5|' ] && [ '$ml2' = 'claude-haiku-5-5|' ] && [ '$ml3' = 'claude-opus-5-6|' ] && [ '$ml4' = 'claude-haiku-5-5|' ]"
JARVIS_ROUTE_TEXT="What's the capital of Portugal?" JC do:voice -p "long rules... JOB: What's the capital of Portugal?" --model claude-opus-5-6 --permission-mode acceptEdits --allowedTools Read Edit </dev/null >/dev/null
check "a background job (do:*) is judged by the job itself, never goes to a model without tools, and never below balanced" "[ \"\$(mmodel)\" = claude-sonnet-5-5 ] && [ \"\$(mlast .base)\" = '' ] && [ \"\$(mulast '[.route, .routed_from] | join(\" \")')\" = 'balanced claude-opus-5-6' ]"
JARVIS_ROUTE_TEXT="review my agents" JC do:agents-review -p "rules... JOB: review my agents" --model claude-opus-5-6 --allowedTools Read </dev/null >/dev/null
check "...and the agents review and its changes (do:agents-*) keep the model their script asks for" "[ \"\$(mmodel)\" = claude-opus-5-6 ]"
# one engine only (Jarvis Chat: each engine keeps its own conversation)
check "route --engine claude keeps the choice among the Claude models, tier by tier" "[ \"\$(mroute \"What's the capital of Portugal?\" --tools none --engine claude | jq -r '[.name, .engine] | join(\" \")')\" = 'fast claude' ] && [ \"\$(mroute 'Refactor the billing module and design the new interfaces' --tools none --engine claude --asked claude-haiku-5-5 | jq -r '[.name, .engine, .changed] | join(\" \")')\" = 'deep claude true' ]"
check "route --engine local keeps even heavy work, and a thread that uses tools, on the local model" "[ \"\$(mroute 'Refactor the billing module and design the new interfaces' --tools none --engine local | jq -r '[.name, .engine, .tier, .env.ANTHROPIC_BASE_URL] | join(\" \")')\" = 'local local complex $MURL' ] && [ \"\$(mroute 'And now fix the bug' --tools some --engine local --asked tiny | jq -r '[.name, .engine, .changed] | join(\" \")')\" = 'local local false' ]"
jq '.models.gem = {"engine": "agy", "model": "gemini-4-neon-high", "label": "Gemini", "rank": 2} | .models["gem-low"] = {"engine": "agy", "model": "gemini-4-neon-low", "rank": 1}' "$MJF" > "$MJF.n" && mv "$MJF.n" "$MJF"
check "another engine of yours (agy) is listed, picked by tier with --engine agy, and never used for Jarvis's own calls" "JM list --json | jq -e '.models[] | select(.name == \"gem\") | .engine == \"agy\" and .available' >/dev/null && [ \"\$(mroute \"What's the capital of Portugal?\" --engine agy | jq -r '[.name, .engine, .model] | join(\" \")')\" = 'gem-low agy gemini-4-neon-low' ] && [ \"\$(mroute 'Refactor the billing module and design the new interfaces' --engine agy | jq -r '[.name, .engine] | join(\" \")')\" = 'gem agy' ] && [ \"\$(MR env PATH=/usr/bin:/bin \"$MB/jarvis-models\" route --json --engine agy --prompt-file '$T/models-stdin.txt' | jq -r .engine)\" = claude ]"
# what Jarvis Chat asks (docs/MODELS.md, "In Jarvis Chat"): Auto on a chat's first message, Auto once the chat is on an
# engine (--engine, above), and a model on this computer picked by hand in its menu
JM set routing off >/dev/null; mroute "What's the capital of Portugal?" --feature chat --tools some > "$T/models-chat-auto.json"; rc=$?; JM set routing on >/dev/null
check "Jarvis Chat, Auto (route --feature chat --tools some): it answers whatever routing is set to, with the keys the chat reads" "[ $rc = 0 ] && jq -e '.routing == \"off\" and .name == \"fast\" and .label == \"Fast (Claude Haiku)\" and .engine == \"claude\" and .model == \"claude-haiku-5-5\" and .env == {} and (.why | length > 0)' '$T/models-chat-auto.json' >/dev/null"
check "...a chat can use tools, so Auto leaves the local model out until it is declared able to use them" "[ \"\$(mroute \"What's the capital of Portugal?\" --feature chat --tools some | jq -r '[.name, .engine] | join(\" \")')\" = 'fast claude' ]"
jq '.models.local.tools = true | .local_rule.tools = "any"' "$MJF" > "$MJF.n" && mv "$MJF.n" "$MJF"
check "...declared (\"tools\": true, and local_rule.tools \"any\"): Auto sends a simple chat message there, and heavy work still to Claude" "[ \"\$(mroute \"What's the capital of Portugal?\" --feature chat --tools some | jq -r '[.name, .engine, .env.ANTHROPIC_BASE_URL] | join(\" \")')\" = 'local local $MURL' ] && [ \"\$(mroute 'Refactor the billing module and design the new interfaces' --feature chat --tools some | jq -r '[.name, .engine] | join(\" \")')\" = 'deep claude' ]"
jq '.models.local.tools = false | .local_rule.tools = "none"' "$MJF" > "$MJF.n" && mv "$MJF.n" "$MJF"
mc1=$(mroute 'Refactor the billing module and design the new interfaces' --feature chat --tools some --asked local | jq -r '[.name, .engine, .model, .env.ANTHROPIC_BASE_URL, .env.ANTHROPIC_AUTH_TOKEN] | join(" ")')
JM set override on >/dev/null; JM rule chat deep >/dev/null
mc2=$(mroute 'Refactor the billing module and design the new interfaces' --feature chat --tools some --asked local | jq -r '[.name, .engine, .model] | join(" ")')
mc3=$(mroute 'Refactor the billing module and design the new interfaces' --feature chat --tools some --asked tiny | jq -r '[.name, .engine, .changed] | join(" ")')
JM set override off >/dev/null; JM rule chat none >/dev/null
check "Jarvis Chat, the local model picked by hand (--asked local): it is that model with its environment, whatever the task, your rules or override say" "[ '$mc1' = 'local local tiny $MURL local' ] && [ '$mc2' = 'local local tiny' ] && [ '$mc3' = 'local local false' ]"
# the local model stops answering
echo local-fails > "$MFX/mode"; : > "$MFX/claude.jsonl"; rm -f "$HR/.local/state/jarvis/limited"
out=$(JC ask -p "What's the capital of Portugal?" --tools "" </dev/null); rc=$?
check "a local model that fails a call: it is run again as the caller asked, the caller gets its answer" "[ $rc = 0 ] && [ \"\$out\" = ok ] && [ \"\$(wc -l < '$MFX/claude.jsonl')\" = 2 ] && [ \"\$(sed -n 1p '$MFX/claude.jsonl' | jq -r .base)\" = '$MURL' ] && [ \"\$(mlast '[.base, (.args | tojson)] | join(\"|\")')\" = '|[\"-p\",\"What'\\''s the capital of Portugal?\",\"--tools\",\"\",\"--strict-mcp-config\",\"--output-format\",\"json\"]' ] && [ \"\$(mulast '[.route, .route_fallback, .ok] | join(\" \")')\" = 'local true true' ]"
check "...its error (it said rate limit) is never taken for Claude's usage limit" "[ ! -e '$HR/.local/state/jarvis/limited' ]"
check "...and it is left alone for a few minutes: the next pick is Claude, and why says so" "mroute \"What's the capital of Portugal?\" --tools none | jq -e '.name == \"fast\" and (.why | test(\"local was left out: its last call failed\"))' >/dev/null"
n0=$(wc -l < "$MFX/claude.jsonl"); out=$(JC mine -p "What's the capital of Portugal?" --model local --tools "" </dev/null); rc=$?
check "a call that asks for the local model itself is never sent to Claude instead: it fails there, once, and the usage line says so" "[ $rc != 0 ] && [ \"\$(( \$(wc -l < '$MFX/claude.jsonl') - n0 ))\" = 1 ] && [ \"\$(mmodel)|\$(mlast .base)\" = 'tiny|$MURL' ] && [ \"\$(mulast '[.feature, .route, .ok, (has(\"route_fallback\"))] | join(\" \")')\" = 'mine local false false' ] && [ ! -e '$HR/.local/state/jarvis/limited' ]"
rm -f "$MFX/mode"; kill "$MSRV" 2>/dev/null; wait "$MSRV" 2>/dev/null
JM local on --url "$MURL" > "$T/models-local-gone.txt" 2>&1
check "local on with nothing answering says what to do (start Ollama, pull the model)" "grep -q 'Nothing answers at $MURL yet' '$T/models-local-gone.txt' && grep -q 'ollama serve' '$T/models-local-gone.txt' && grep -q 'ollama pull tiny' '$T/models-local-gone.txt'"
JC ask -p "What's the capital of Portugal?" --tools "" </dev/null >/dev/null
check "a local model that is switched on but not answering: the task falls back to Claude, and why says so" "[ \"\$(mmodel)\" = claude-haiku-5-5 ] && [ \"\$(mlast .base)\" = '' ] && mroute \"What's the capital of Portugal?\" --tools none | jq -e '.name == \"fast\" and .engine == \"claude\" and (.why | test(\"local was left out: nothing answers at\"))' >/dev/null"
check "route --engine local with no local model answering: routed as usual, and why says so" "mroute 'Refactor the billing module and design the new interfaces' --tools none --engine local | jq -e '.name == \"deep\" and .engine == \"claude\" and (.why | test(\"no local model is switched on and answering, so it is routed as usual\"))' >/dev/null"
JM test local > "$T/models-test-gone.txt" 2>&1; rc=$?
check "test local then exits 1 and says what to do" "[ $rc = 1 ] && grep -q '✗ nothing answers at $MURL' '$T/models-test-gone.txt' && grep -q 'ollama pull tiny' '$T/models-test-gone.txt'"
check "doctor's line says the local model isn't answering" "! JM doctor > '$T/models-doc.txt' && grep -q \"routing on; local model tiny isn't answering\" '$T/models-doc.txt'"
JM local off >/dev/null
check "local off: nothing goes there any more" "jq -e '.models.local.enabled == false' '$MJF' >/dev/null && [ \"\$(mroute \"What's the capital of Portugal?\" --tools none | jq -r .name)\" = fast ]"

# ---- the usage log still reads, and says what was picked
MR "$MB/jarvis-stats" --json all > "$T/models-stats.json" 2>/dev/null
check "jarvis-stats still reads usage.jsonl with the new fields in it" "jq -e --argjson n \"\$(wc -l < '$MU')\" '.claudeCalls == \$n and (.features | length) > 3' '$T/models-stats.json' >/dev/null && MR '$MB/jarvis-stats' all | grep -q 'By feature'"
check "jarvis-models log shows the last calls it looked at" "JM log 50 | grep -Eq 'do:voice +standard chat +balanced instead of claude-opus-5-6' && JM log 50 | grep -q 'local (the call named no model); that failed, so it ran as the caller asked' && JM log --json | jq -e 'length > 5' >/dev/null"

# ---- jarvis-do: with routing on, the job decides the model; off, it is Opus as before
mset; printf 'JARVIS_USER_NAME="Sam"\n' > "$HR/.config/jarvis/kit.env"; : > "$MFX/claude.jsonl"
MDO() { MR "$MB/jarvis-do" --quiet --wait "$@" >/dev/null 2>&1; }
MDO "research the cheapest 1TB NVMe in the UK"; md0=$(mmodel)
JM set routing on >/dev/null
MDO "research the cheapest 1TB NVMe in the UK"; md1="$(mmodel) $(mlast .base)"
MDO "find out why the importer fails on big files, refactor it and design a streaming version"; md2=$(mmodel)
MDO --read-only --no-send "summarise the notes in this folder"; md3="$(mmodel) $(mlast '.args | index("--permission-mode") as $i | .[$i + 1]')"
check "jarvis-do, routing off: Opus, as before" "[ '$md0' = claude-opus-5-6 ]"
check "jarvis-do, routing on: a lookup runs on the balanced model, a hard job on the deep one, a light read-only one never below balanced" "[ '$md1' = 'claude-sonnet-5-5 ' ] && [ '$md2' = claude-opus-5-6 ] && [ '$md3' = 'claude-sonnet-5-5 default' ]"
check "...and the job's usage line says where it came from" "[ \"\$(mulast '[.feature, .route, .routed_from] | join(\" \")')\" = 'do:manual balanced claude-opus-5-6' ]"

# ---- how a task is judged: a table of prompts, English and Portuguese
cat > "$T/models-judge.py" <<'PY'
import importlib.machinery, importlib.util, sys
ld = importlib.machinery.SourceFileLoader("jarvis_models", sys.argv[1])
jm = importlib.util.module_from_spec(importlib.util.spec_from_loader("jarvis_models", ld)); ld.exec_module(jm)
LONG = "Here are the meeting notes. " + "The team talked about the launch, the budget and who does what. " * 80
CASES = [   # (name, prompt, tools, permission mode, type, tier)
    ("short_question", "What's the capital of Portugal?", "none", "", "chat", "simple"),
    ("pergunta_curta", "Quantos dias tem fevereiro em 2028?", "none", "", "chat", "simple"),
    ("yes_or_no", "Is 91 a prime number?", "none", "", "chat", "simple"),
    ("one_line_command", "open Safari", "some", "", "ops", "simple"),
    ("comando", "abre o Spotify", "some", "", "ops", "simple"),
    ("summary", "Summarise this email in two lines: the meeting moved to Friday at 10.", "none", "", "summarise", "simple"),
    ("resumo", "Resume este email em duas frases: a reunião passou para sexta às 10h.", "none", "", "summarise", "simple"),
    ("extract", "Extract the dates and amounts from this invoice: 12 March, 400 euros; 3 April, 150 euros.", "none", "", "summarise", "simple"),
    ("classify", "Classify this message as urgent or not: the server is down again.", "none", "", "summarise", "simple"),
    ("translate", "Translate into English: Olá, tudo bem?", "none", "", "write", "simple"),
    ("traduz", "Traduz para inglês: Olá, tudo bem?", "none", "", "write", "simple"),
    ("rewrite", "Rewrite this so it is friendlier: Send me the file today.", "none", "", "write", "simple"),
    ("format", "Format this list as a table: apples 3, pears 5, plums 9", "none", "", "write", "simple"),
    ("long_summary_is_not_hard", "Summarise these notes. " + LONG, "none", "", "summarise", "standard"),
    ("one_heavy_word", "Plan my week around the three client meetings", "none", "", "chat", "standard"),
    ("write_from_notes", "Draft a proposal for the new client covering scope, timeline and price. " + "Use these notes from the call. " * 12, "none", "", "write", "standard"),
    ("lookup", "research the cheapest 1TB NVMe in the UK", "some", "", "research", "simple"),
    ("lookup_as_a_job", "research the cheapest 1TB NVMe in the UK", "some", "acceptEdits", "research", "standard"),
    ("pesquisa", "Pesquisa os melhores CRM para uma equipa pequena e compara os preços", "some", "", "research", "simple"),
    ("small_code", "Add a unit test for the date parser", "some", "", "code", "simple"),
    ("bug", "fix the 4-finger swipe bug", "some", "", "code", "standard"),
    ("bug_as_a_job", "fix the 4-finger swipe bug", "some", "acceptEdits", "code", "complex"),
    ("refactor_and_design", "Refactor the billing module to separate invoice generation from tax calculation, and design the new interfaces", "some", "", "code", "complex"),
    ("porque_falha", "Porque é que o deploy falha? Investiga e corrige.", "some", "", "code", "complex"),
    ("porque_com_acento", "O site está lento. Porquê? Analisa o desempenho do servidor.", "some", "", "chat", "complex"),
    ("migracao", "Planeia a migração da base de dados para Postgres passo a passo e analisa os riscos", "some", "", "code", "complex"),
    ("why_and_tradeoffs", "Why did churn go up last quarter? Analyse the numbers and give me the trade-offs of each fix.", "none", "", "chat", "complex"),
    ("proof", "Prove that the sum of two even numbers is even, step by step.", "none", "", "chat", "complex"),
    ("numbered_steps", "Do this:\n1. read the three reports\n2. compare the totals\n3. investigate any gap\n4. write up what you found", "some", "", "research", "complex"),
    ("arquitetura", "Desenha a arquitetura do novo serviço de notificações e avalia os prós e contras de cada opção", "none", "", "chat", "complex"),
    ("question_about_a_picture", "What does the error in the screenshot at /tmp/shot.png say?", "some", "", "chat", "simple"),
    ("light_job_is_never_simple", "summarise the notes in this folder", "some", "acceptEdits", "summarise", "standard"),
    ("empty", "", "none", "", "chat", "simple"),
]
for name, prompt, tools, mode, kind, tier in CASES:
    j = jm.judge(prompt, tools, mode)
    print(("ok" if (j["type"], j["tier"]) == (kind, tier) else "FAILED"), name, j["type"], j["tier"], "|", "; ".join(j["signals"]))
again = [jm.judge(c[1], c[2], c[3]) for c in CASES] == [jm.judge(c[1], c[2], c[3]) for c in CASES]
print("ok" if again else "FAILED", "the_same_prompt_always_gets_the_same_answer")
print("ok" if jm.judge("Read /tmp/shot.png")["attachment"] and jm.judge("veja o ficheiro em anexo")["attachment"] and not jm.judge("hello")["attachment"] else "FAILED", "sees_an_attachment")
cfg = jm.Config("/nonexistent/models.json")
print("ok" if cfg.find("opus") == "deep" and cfg.find("claude-sonnet-5-5") == "balanced" and cfg.find("fast") == "fast" and cfg.find("gpt") is None else "FAILED", "finds_a_model_by_name_id_or_alias")
print("ok" if jm.glob_match({"do:*": 1, "do:agents-*": 2, "do:agents-review": 3}, "do:agents-review") == "do:agents-review" and jm.glob_match({"do:*": 1, "do:agents-*": 2}, "do:agents-apply") == "do:agents-*" and jm.glob_match({"do:*": 1}, "eod") is None else "FAILED", "the_longest_matching_glob_wins")
PY
HOME="$HR" PYTHONDONTWRITEBYTECODE=1 python3 -I -B "$T/models-judge.py" "$KIT/modules/core/home/.local/bin/jarvis-models" > "$T/models-judge.txt" 2>&1
mjn=$(grep -c '^ok ' "$T/models-judge.txt"); mjf=$(grep -vc '^ok ' "$T/models-judge.txt")
check "how a task is judged: $mjn prompts and rules, English and Portuguese, each get the type and tier expected" "[ $mjn = 37 ] && [ $mjf = 0 ]" || grep -v '^ok ' "$T/models-judge.txt" | sed 's/^/      /'
check "jarvis-models runs isolated: a json.py planted next to where it is run from is never imported" "mkdir -p '$T/models-planted' && echo 'raise SystemExit(\"planted\")' > '$T/models-planted/json.py' && (cd '$T/models-planted' && MR env PYTHONPATH='$T/models-planted' python3 '$MB/jarvis-models' list --json | jq -e .routing >/dev/null)"

# ---- a call Claude answers with an error says why in the usage line; one that works has no such field
mset; echo api-error > "$MFX/mode"; JC t-err -p hi --model claude-opus-5-6 </dev/null >/dev/null 2>&1; rm -f "$MFX/mode"
check "a failed Claude call keeps Claude's message in the usage line (the first 200 characters), with everything else as before" "[ \"\$(mulast '[.ok, .feature, (.error | length), .error[0:22]] | join(\"|\")')\" = 'false|t-err|200|API Error: 401 expired' ] && [ \"\$(mulast 'del(.error) | keys | tojson')\" = '$OLDKEYS' ] && [ ! -e '$HR/.local/state/jarvis/limited' ]"
JC t-err -p hi --model claude-opus-5-6 </dev/null >/dev/null
check "...and a call that works has no error field" "[ \"\$(mulast '[.ok, .feature, has(\"error\")] | join(\"|\")')\" = 'true|t-err|false' ]"
