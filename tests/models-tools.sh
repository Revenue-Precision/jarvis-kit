# shellcheck shell=bash
# tests/models-tools.sh — sourced by tests/run.sh right after tests/models.sh (uses its HR, MB, MFX, MU, MJF, MR, JM, JC,
# mset, mroute, mmodel, mlast, mulast and OLDKEYS).
# The layer over all your models: your other AI tools as real workers (jarvis-models connect / give / run / ask /
# savings), the choice across them, and jarvis-claude handing a call that only needs an answer to the one picked,
# falling back when it fails, and spilling over while Claude is at its usage limit.
# codex, gemini and agy are stand-ins that write down what they were given; "a model on this computer" is the small
# web server of tests/models/, which also answers the OpenAI way. Nothing here reaches OpenAI, Google, Ollama or the
# network, and no real tool is ever started.
for f in codex gemini agy; do cp "$KIT/tests/models/$f" "$MFX/bin/$f"; chmod +x "$MFX/bin/$f"; done
tcalls() { if [ -f "$MFX/$1.jsonl" ]; then wc -l < "$MFX/$1.jsonl" | tr -d ' '; else echo 0; fi; }   # times a stand-in ran
tlast() { tail -1 "$MFX/$1.jsonl" | jq -r "$2"; }                                                     # of its last call
tclear() { rm -f "$MFX"/mode-* "$MFX/mode" "$MFX/chat.jsonl.mode" "$HR/.local/state/jarvis/models-reach.json" "$HR/.local/state/jarvis/limited"; }
limit_now() { mkdir -p "$HR/.local/state/jarvis"; jq -cn --argjson u "$(( $(date +%s) + 3600 ))" '{until: $u, reason: "limit"}' > "$HR/.local/state/jarvis/limited"; }
SUM="Summarise this email in two lines: the meeting moved to Friday at 10."
CODE="Explain what this function does: def f(x): return x*2"
HARD="Refactor the billing module and design the new interfaces"
LONGSUM="Summarise these notes. $(printf 'The team talked about the launch, the budget and who does what. %.0s' $(seq 300))"

python3 "$MFX/server.py" "$MFX/port2" "$MFX/chat.jsonl" & TSRV=$!
for _ in $(seq 50); do [ -s "$MFX/port2" ] && break; sleep 0.1; done; TURL="http://127.0.0.1:$(cat "$MFX/port2" 2>/dev/null)"

# ---- connecting them
mset "set routing on"; tclear
JM connect > "$T/tools-overview.txt" 2>&1
check "connect, alone: says which tools are on this computer and how to connect each" "grep -q 'codex .*installed: jarvis-models connect codex' '$T/tools-overview.txt' && grep -q 'gemini .*installed: jarvis-models connect gemini' '$T/tools-overview.txt' && grep -q 'jarvis-models connect --all' '$T/tools-overview.txt' && grep -q 'openai' '$T/tools-overview.txt'"
JM connect --json > "$T/tools-overview.json" 2>/dev/null
check "connect --json, for a program (Jarvis Chat's Settings): every tool in its group, which were found, and what connect --all would add" "jq -e '([.tools[] | [.tool, .group] | join(\" \")] == [\"codex plan\", \"gemini plan\", \"agy plan\", \"ollama here\", \"lmstudio here\", \"openai key\", \"google key\", \"mistral key\", \"groq key\", \"deepseek key\", \"openrouter key\", \"xai key\", \"api other\"]) and ([.tools[] | select(.found) | .tool] == [\"codex\", \"gemini\", \"agy\"]) and .ready == [\"codex\", \"gemini\", \"agy\"] and ([.tools[].models[]] == []) and .routing == \"on\" and (.tools[] | select(.tool == \"xai\") | .key_env == \"XAI_API_KEY\" and .url == \"https://api.x.ai/v1\") and ([.claude[].name] == [\"fast\", \"balanced\", \"deep\"]) and (.local | length == 1 and .[0].name == \"local\" and .[0].enabled == false and .[0].has == [])' '$T/tools-overview.json' >/dev/null"
JM connect --all > "$T/tools-all.txt" 2>&1
check "connect --all adds the command-line tools found: ChatGPT (codex), Gemini (two models), Gemini through Antigravity" "jq -e '.models | (.codex.engine == \"codex\") and (.[\"gemini-flash\"].engine == \"gemini\") and (.[\"gemini-pro\"].model == \"pro\") and (.agy.engine == \"agy\")' '$MJF' >/dev/null && grep -q 'codex is connected: ChatGPT (Codex). It takes simple and standard code tasks' '$T/tools-all.txt'"
check "...each with what it takes ahead of Claude, as a plan you already pay; the strong Gemini model is given nothing by itself" "jq -e '.models | (.codex.takes == {types: [\"code\"], tiers: [\"simple\", \"standard\"]}) and (.[\"gemini-flash\"].takes.types == [\"summarise\", \"research\"]) and (.[\"gemini-pro\"] | has(\"takes\") | not) and (.codex.cost == \"plan\")' '$MJF' >/dev/null"
check "...and connecting again adds nothing and says so" "JM connect --all | grep -q 'Nothing new to connect'"
JM connect ollama --url "$TURL" > "$T/tools-ollama.txt" 2>&1
check "connect ollama: the model the server has is taken, it is free, on this computer, takes simple tasks of any kind, and only reads a few pages" "jq -e '.models.ollama | .engine == \"api\" and .model == \"tiny:latest\" and .url == \"$TURL/v1\" and .cost == \"free\" and .takes == {types: [\"*\"], tiers: [\"simple\"]} and .max_chars == 12000' '$MJF' >/dev/null && grep -q 'ollama is connected: tiny:latest (on this computer). It takes simple tasks of any kind' '$T/tools-ollama.txt'"
check "list --json: every model says what it costs and whether it is on this computer, and still has the keys Jarvis Chat reads" "JM list --json | jq -e '([.models[] | has(\"name\") and has(\"label\") and has(\"engine\") and has(\"model\") and has(\"enabled\") and has(\"available\") and has(\"cost\")] | all) and (.models[] | select(.name == \"ollama\") | .here and .available and .cost == \"free\") and (.models[] | select(.name == \"deep\") | .cost == \"plan\" and (.here | not)) and .spill == true' >/dev/null"
check "connect --json afterwards: each tool has its models, as list --json gives them; nothing is left to connect; a server at an address of its own is under \"other\"" "JM connect --json | jq -e '(.tools[] | select(.tool == \"gemini\") | [.models[].name] == [\"gemini-flash\", \"gemini-pro\"]) and (.tools[] | select(.tool == \"codex\") | .models[0] | .label == \"ChatGPT (Codex)\" and .available and .cost == \"plan\" and .takes.types == [\"code\"]) and .ready == [] and (.tools[] | select(.tool == \"api\") | .group == \"other\" and .models[0].name == \"ollama\" and .models[0].here)' >/dev/null"
check "has: the models a server says it has, with no key for one on this computer; said plainly when nothing answers" "[ \"\$(JM has api --url '$TURL')\" = tiny:latest ] && JM has ollama --url '$TURL' --json | jq -e '.ok and .models == [\"tiny:latest\"]' >/dev/null && ! JM has lmstudio --url http://127.0.0.1:1 --json > '$T/tools-has0.json' && jq -e '(.ok | not) and .reason == \"silent\" and (.why | test(\"Nothing answers\"))' '$T/tools-has0.json' >/dev/null"
check "has, for a service paid per use: it needs a key (the one kept, the variable, or --key-stdin for this one question), and the key it is given is kept nowhere" "! MR env -u XAI_API_KEY '$MB/jarvis-models' has xai --json > '$T/tools-has1.json' && jq -e '(.ok | not) and .reason == \"key\"' '$T/tools-has1.json' >/dev/null && printf 'not-a-real-key\n' | JM has api --url '$TURL' --key-stdin --json | jq -e '.ok and .models == [\"tiny:latest\"]' >/dev/null && ! printf '\n' | JM has api --url '$TURL' --key-stdin --json > '$T/tools-has2.json' && jq -e '.reason == \"key\"' '$T/tools-has2.json' >/dev/null && ! grep -rqs not-a-real-key '$HR/.config' '$HR/.local/state' && ! JM has nothing-like-it 2>/dev/null"
GBK="grok_$(printf '0%.0s' $(seq 32))_$(printf '0%.0s' $(seq 64))"   # the shape of a Grok Build token: not a key for xAI's API
printf 'refused-400\n' | JM has api --url "$TURL" --key-stdin --json > "$T/tools-has3.json"; rc3=$?
printf '%s\n' "$GBK" | JM has xai --url "$TURL" --key-stdin --json > "$T/tools-has4.json"
printf 'refused-401\n' | JM has openai --url "$TURL" --key-stdin --json > "$T/tools-has5.json"
printf 'broken-400\n' | JM has api --url "$TURL" --key-stdin --json > "$T/tools-has6.json"
printf '%s\n' "$GBK" | JM has xai --url "$TURL" --key-stdin > "$T/tools-has7.txt" 2>&1
check "has: a key the server refuses is said to be the key, in the server's own words, also when it answers 400 the way xAI does; another 400 is not about the key" "[ $rc3 = 1 ] && jq -e '(.ok | not) and .reason == \"key\" and (.said | startswith(\"Incorrect API key provided\")) and (.why | test(\"refused that key: Incorrect API key\"))' '$T/tools-has3.json' >/dev/null && jq -e '.reason == \"key\" and .said == \"Invalid API key\" and (.why | startswith(\"OpenAI\"))' '$T/tools-has5.json' >/dev/null && jq -e '.reason == \"error\" and (has(\"said\") | not) and (has(\"key_for\") | not)' '$T/tools-has6.json' >/dev/null"
check "...and a key that belongs to another product says whose it is: a Grok Build key is not one for xAI's API, whose keys start with xai-" "jq -e '.reason == \"key\" and .key_for == \"Grok Build\" and .key_starts == \"xai-\" and .key_from == \"console.x.ai\" and (.why | test(\"That key is for Grok Build, not for xAI.s API\"))' '$T/tools-has4.json' >/dev/null && grep -q 'get one at console.x.ai' '$T/tools-has7.txt' && jq -e '(has(\"key_for\") | not)' '$T/tools-has3.json' >/dev/null && ! grep -rqs '$GBK' '$HR/.config' '$HR/.local/state'"
JM connect api --url "$TURL" --model tiny:latest --name picky >/dev/null 2>&1; jq '.models.picky.token = "refused-400"' "$MJF" > "$MJF.tmp" && mv "$MJF.tmp" "$MJF"
JM test picky > "$T/tools-picky.txt" 2>&1; rcp=$?; JM disconnect picky >/dev/null 2>&1
check "...a model whose key the server refuses that way says it is the key, when tested or asked" "[ $rcp != 0 ] && grep -q \"picky: tiny:latest (api) ✗ its key wasn't accepted (400). Set it again: jarvis-models key picky\" '$T/tools-picky.txt' && jq -e '.models | has(\"picky\") | not' '$MJF' >/dev/null"
JM connect xai --model "Grok Test 1" > "$T/tools-display.txt" 2>&1; rcd=$?
check "connect with a model's display name: nothing is written, and it asks for the id the provider uses" "[ $rcd = 2 ] && grep -q 'looks like the model.s display name. Say its id' '$T/tools-display.txt' && grep -q 'jarvis-models has xai lists them' '$T/tools-display.txt' && jq -e '.models | has(\"xai\") | not' '$MJF' >/dev/null"
check "list in words: who takes what ahead of Claude, cheapest first, and what happens at Claude's limit" "JM list > '$T/tools-list.txt' && grep -A1 'Ahead of Claude' '$T/tools-list.txt' | grep -q 'ollama .*simple tasks of any kind (on this computer)' && grep -q 'gemini-flash .*simple and standard summarise and research tasks (a plan you already pay)' '$T/tools-list.txt' && grep -q 'goes to one of the others instead of waiting' '$T/tools-list.txt'"
JM connect lmstudio --url http://127.0.0.1:1 > "$T/tools-nothing.txt" 2>&1; rc=$?
check "connect a local server that isn't running: nothing is written, and it says what to do" "[ $rc != 0 ] && grep -q 'Nothing answers at http://127.0.0.1:1/v1' '$T/tools-nothing.txt' && jq -e '.models | has(\"lmstudio\") | not' '$MJF' >/dev/null"
JM connect openai > "$T/tools-openai0.txt" 2>&1; rc0=$?; MR env -u OPENAI_API_KEY "$MB/jarvis-models" connect openai --model gpt-test > "$T/tools-openai.txt" 2>&1
check "connect an API that is paid per use: it needs the model's name, is given nothing by itself, and asks for a key" "[ $rc0 != 0 ] && grep -q 'Say which of its models' '$T/tools-openai0.txt' && jq -e '.models.openai | .engine == \"api\" and .url == \"https://api.openai.com/v1\" and .cost == \"metered\" and .key_env == \"OPENAI_API_KEY\" and (has(\"takes\") | not)' '$MJF' >/dev/null && grep -q 'jarvis-models key openai' '$T/tools-openai.txt' && grep -q 'given nothing by itself' '$T/tools-openai.txt'"
check "...without a key it isn't ready, and why says so" "MR env -u OPENAI_API_KEY '$MB/jarvis-models' list --json | jq -e '.models[] | select(.name == \"openai\") | (.available | not) and (.why | test(\"no API key yet\")) and .key == \"\"' >/dev/null"
check "...list --json says where a key is: in the variable its service names" "MR env OPENAI_API_KEY=not-a-real-key '$MB/jarvis-models' connect --json | jq -e '.tools[] | select(.tool == \"openai\") | .found and .models[0].key == \"env\" and .models[0].available' >/dev/null"
printf 'not-a-real-key\n' | JM key openai > "$T/tools-key.txt" 2>&1
check "key: read from stdin, kept in a file only you can read, never printed; then the model is ready" "[ \"\$(cat '$HR/.config/jarvis/keys/openai')\" = not-a-real-key ] && [ \"\$(stat -c %a '$HR/.config/jarvis/keys/openai' 2>/dev/null || stat -f %Lp '$HR/.config/jarvis/keys/openai')\" = 600 ] && [ \"\$(stat -c %a '$HR/.config/jarvis/keys' 2>/dev/null || stat -f %Lp '$HR/.config/jarvis/keys')\" = 700 ] && ! grep -q not-a-real-key '$T/tools-key.txt' && MR env -u OPENAI_API_KEY '$MB/jarvis-models' list --json | jq -e '.models[] | select(.name == \"openai\") | .available and .key == \"file\"' >/dev/null"
JM key openai --forget >/dev/null; JM disconnect openai > "$T/tools-disc.txt" 2>&1
check "key --forget and disconnect: the key and the model are gone; a Claude model can't be disconnected" "[ ! -e '$HR/.config/jarvis/keys/openai' ] && jq -e '.models | has(\"openai\") | not' '$MJF' >/dev/null && ! JM disconnect fast > '$T/tools-disc2.txt' 2>&1 && grep -q \"isn't one of the tools connect adds\" '$T/tools-disc2.txt'"
check "the kit's defaults are untouched by all this: the shipped models.json still has only Claude and the switched-off local model" "jq -e '.models | keys == [\"balanced\", \"deep\", \"fast\", \"local\"]' '$KIT/modules/core/home/.config/jarvis/models.json' >/dev/null"

# ---- the choice across all of them
tr1=$(mroute "$SUM" --tools none --runs all | jq -r '[.name, .engine, .run] | join(" ")')
JM give ollama anything --up-to standard >/dev/null   # it may take longer work too...
tr2=$(mroute "$LONGSUM" --tools none --runs all | jq -r '[.name, .tier] | join(" ")'); tr2w=$(mroute "$LONGSUM" --tools none --runs all | jq -r .why)
tr3=$(mroute "$HARD" --tools none --runs all | jq -r '[.name, .engine, (.run // "")] | join(" ")')
JM give ollama anything >/dev/null
check "a call that only needs an answer: a small summary goes to the model on this computer (free), ahead of your plans" "[ '$tr1' = 'ollama api direct' ]"
check "...a long one is more than it reads (max_chars), so it goes to the tool that takes summaries, and why says so" "[ '$tr2' = 'gemini-flash standard' ] && grep -q 'ollama was left out: the prompt is too long for it' <<<\"\$tr2w\""
check "...heavy work stays on Claude's strongest" "[ '$tr3' = 'deep claude ' ]"
JM give ollama nothing > "$T/tools-give0.txt" 2>&1
tr4=$(mroute "$CODE" --tools none --runs all | jq -r .name); tr5=$(mroute "$SUM" --tools none --runs all | jq -r .name); tr6=$(mroute "What's the capital of Portugal?" --tools none --runs all | jq -r .name)
check "give <name> nothing: it takes nothing by itself; then a small code question goes to ChatGPT, a summary to Gemini, a chat question to Claude" "grep -q 'given nothing by itself' '$T/tools-give0.txt' && [ '$tr4 $tr5 $tr6' = 'codex gemini-flash fast' ]"
JM give ollama anything > "$T/tools-give1.txt" 2>&1; JM give gemini-pro research write --up-to complex > "$T/tools-give2.txt" 2>&1
check "give: what a model takes is yours to say, in words" "grep -q 'ollama takes simple tasks of any kind' '$T/tools-give1.txt' && grep -q 'gemini-pro takes simple, standard and complex research and write tasks' '$T/tools-give2.txt' && jq -e '.models[\"gemini-pro\"].takes == {types: [\"research\", \"write\"], tiers: [\"simple\", \"standard\", \"complex\"]}' '$MJF' >/dev/null && ! JM give ollama poetry >/dev/null 2>&1 && ! JM give fast code >/dev/null 2>&1"
JM give gemini-pro nothing >/dev/null
tr7=$(mroute "$SUM" --tools none | jq -r '[.name, (.run // "")] | join(" ")'); tr8=$(mroute "$SUM" --tools some --runs all | jq -r .name); tr9=$(mroute "$SUM" --feature chat --tools some | jq -r .engine)
check "a caller that doesn't say it can hand the call over (Jarvis Chat, an older script) only ever gets Claude or the local model" "[ '$tr7' = 'fast ' ] && [ '$tr8' = fast ] && [ '$tr9' = claude ]"
check "explain says which of all your models a question would get, and that it only gets the prompt" "JM explain \"$SUM\" > '$T/tools-explain.txt' && grep -q '^Model: ollama: tiny:latest (on this computer)' '$T/tools-explain.txt' && grep -q 'It runs on this computer' '$T/tools-explain.txt' && JM explain \"\$LONGSUM\" | grep -q 'It is one of your other tools: it gets the prompt and nothing else'"

# ---- jarvis-claude hands the call to the one picked
: > "$MFX/claude.jsonl"; : > "$MU"; tclear
out=$(JC ask -p "$SUM" --tools "" --no-session-persistence </dev/null); rc=$?
check "a plain call (a prompt, no tools): the model on this computer answers, claude is never started, and what it thought to itself isn't in the answer" "[ $rc = 0 ] && [ \"\$out\" = \"local: \${SUM:0:80}\" ] && [ \"\$(tcalls claude)\" = 0 ]"
check "...its usage line has every key the old ones have (cost 0), and says where it went" "[ \"\$(mulast 'keys - [\"route\",\"routed_model\",\"routed_from\",\"engine\",\"tier\",\"type\"] | tojson')\" = '$OLDKEYS' ] && [ \"\$(mulast '[.feature, .route, .engine, .model, .cost, .ok, .tier, .type, .in, .out] | join(\" \")')\" = 'ask ollama api tiny:latest 0 true simple summarise 9 3' ]"
check "...the server was asked the OpenAI way, for that model, with the prompt as it was" "[ \"\$(tail -1 '$MFX/chat.jsonl' | jq -r '[.body.model, .body.stream, (.body.messages | length), .body.messages[0].role, .body.messages[0].content] | join(\"|\")')\" = \"tiny:latest|false|1|user|$SUM\" ]"
out=$(printf 'the meeting moved to Friday\n' | JC ask -p "Summarise this in one line:" --tools "" --append-system-prompt "Answer in Portuguese."); rc=$?
check "the system prompt and what came in on stdin are handed over too" "[ $rc = 0 ] && [ \"\$(tail -1 '$MFX/chat.jsonl' | jq -r '[.body.messages[0].role, .body.messages[0].content, .body.messages[1].content] | join(\"|\")')\" = \"system|Answer in Portuguese.|Summarise this in one line:

the meeting moved to Friday\" ]"
out=$(printf '%s' "$LONGSUM" | JC ask -p --tools ""); rc=$?
check "a long summary, on stdin: Gemini's command line gets it on stdin, with --output-format json, in an empty folder of its own" "[ $rc = 0 ] && [ \"\$out\" = \"gemini: \${LONGSUM:0:80}\" ] && [ \"\$(tlast gemini '.args | join(\" \")')\" = '-m flash --output-format json' ] && [ \"\$(tlast gemini .stdin)\" = \"\$LONGSUM\" ] && [ \"\$(tlast gemini .files_here)\" = 0 ] && [ \"\$(mulast '[.route, .engine, .in, .out] | join(\" \")')\" = 'gemini-flash gemini 12 5' ]"
JM give ollama nothing >/dev/null
out=$(JC ask -p "$CODE" --tools "" </dev/null); rc=$?
check "a small code question: ChatGPT through codex exec, read-only, nothing kept, the prompt on stdin and the answer from the file it writes" "[ $rc = 0 ] && [ \"\$out\" = \"codex: $CODE\" ] && [ \"\$(tlast codex '.args | map(select(test(\"answer.txt\$\") | not)) | join(\" \")')\" = 'exec --skip-git-repo-check --ephemeral --sandbox read-only -o -' ] && [ \"\$(tlast codex .stdin)\" = \"$CODE\" ] && [ \"\$(tlast codex .files_here)\" = 0 ] && [ \"\$(tcalls claude)\" = 0 ]"
echo old > "$MFX/mode-codex"; out=$(JC ask -p "$CODE" --tools "" </dev/null); rm -f "$MFX/mode-codex"
check "...an older codex that doesn't know --ephemeral is run again without it" "[ \"\$out\" = \"codex: $CODE\" ] && [ \"\$(tlast codex '.args | index(\"--ephemeral\")')\" = null ]"
JM give agy code >/dev/null; JM give codex nothing >/dev/null
out=$(JC ask -p "$CODE" --tools "" </dev/null); rc=$?
check "Gemini through Antigravity: run the way Jarvis Chat runs it, the answer read from its stream" "[ $rc = 0 ] && [ \"\$out\" = \"agy: $CODE\" ] && [ \"\$(tlast agy '.args[0:4] | join(\" \")')\" = '--model gemini-4-neon-high --output-format stream-json' ] && [ \"\$(tlast agy '.args[4]')\" = \"--print=$CODE\" ]"
echo nomodel > "$MFX/mode-agy"; out=$(JC ask -p "$CODE" --tools "" </dev/null); rc=$?; rm -f "$MFX/mode-agy"
check "...an account that doesn't have that Gemini model: run again without --model, on the one agy itself is set to" "[ $rc = 0 ] && [ \"\$out\" = \"agy: $CODE\" ] && [ \"\$(tlast agy '.args[0:2] | join(\" \")')\" = '--output-format stream-json' ]"
JM give agy summarise research --up-to standard >/dev/null; JM give codex code --up-to standard >/dev/null; JM give ollama anything >/dev/null
jq '.models.mine = {"engine": "cli", "model": "m1", "command": ["sh", "-c", "printf \"mine(%s): \" \"$1\"; cat", "x", "{model}"], "takes": {"types": ["write"], "tiers": ["simple"]}, "cost": "free"}' "$MJF" > "$MJF.n" && mv "$MJF.n" "$MJF"
JM give ollama nothing >/dev/null
out=$(JC ask -p "Translate into English: Olá, tudo bem?" --tools "" </dev/null)
check "any other command-line tool (engine \"cli\"): your own command, the prompt on stdin, what it prints is the answer" "[ \"\$out\" = 'mine(m1): Translate into English: Olá, tudo bem?' ]"
jq 'del(.models.mine)' "$MJF" > "$MJF.n" && mv "$MJF.n" "$MJF"; JM give ollama anything >/dev/null
# what stays Claude's
n0=$(tcalls claude)
JC ask -p "$SUM" </dev/null >/dev/null; s1="$(mmodel) $(mulast .engine)"
JC ask -p "$SUM" --tools "" --allowedTools mcp__claude_ai_Gmail__search_threads </dev/null >/dev/null; s2=$(mmodel)
JC ask -p "$SUM" --tools "" --resume 11111111-1111-1111-1111-111111111111 </dev/null >/dev/null; s3=$(mmodel)
JC ask -p "$SUM" --tools "" --json-schema '{"type":"object"}' </dev/null >/dev/null; s4=$(mmodel)
JC ask -p "What is in the screenshot at /tmp/shot.png?" --tools "" </dev/null >/dev/null; s5=$(mmodel)
JC brief-say -p "$SUM" --model claude-haiku-5-5 --tools "" </dev/null >/dev/null; s6="$(mmodel) $(mulast '.engine // ""')"
check "what stays Claude's: a call that may use tools or a connector, continues a conversation, has an option the others don't have, or something attached" "[ '$s1' = 'claude-haiku-5-5 claude' ] && [ '$s2' = claude-haiku-5-5 ] && [ '$s3' = claude-haiku-5-5 ] && [ '$s4' = claude-haiku-5-5 ] && [ '$s5' = claude-haiku-5-5 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 6 ]"
check "...and a script that names its model keeps it, as before" "[ '$s6' = 'claude-haiku-5-5 ' ]"
JM rule brief-say auto >/dev/null; out=$(JC brief-say -p "$SUM" --model claude-haiku-5-5 --tools "" </dev/null); JM rule brief-say none >/dev/null
check "...until a rule of yours says judge it: then it goes where the task fits, and the usage line says what it was moved from" "[ \"\$out\" = \"local: \${SUM:0:80}\" ] && [ \"\$(mulast '[.route, .routed_from] | join(\" \")')\" = 'ollama claude-haiku-5-5' ]"
JM set routing suggest >/dev/null; n0=$(tcalls claude); JC ask -p "$SUM" --tools "" </dev/null >/dev/null; JM set routing on >/dev/null
check "routing suggests only: claude runs as asked, and never one of the other tools" "[ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ \"\$(mulast '.suggest')\" != ollama ] && [ \"\$(mulast '.engine // \"\"')\" = '' ]"
JM set routing off >/dev/null; n0=$(tcalls claude); JC ask -p "$SUM" --tools "" </dev/null >/dev/null; JM set routing on >/dev/null
check "routing off: nothing of this happens, claude runs exactly as asked" "[ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ \"\$(mulast 'keys | tojson')\" = '$OLDKEYS' ]"

# ---- one that fails
tclear; echo fail > "$MFX/chat.jsonl.mode"; n0=$(tcalls claude); g0=$(tcalls gemini)
out=$(JC ask -p "$SUM" --tools "" </dev/null); rc=$?
check "the model on this computer fails a call: the next choice takes it (Gemini), the caller gets an answer, and the usage line says there was a fallback" "[ $rc = 0 ] && [ \"\$out\" = \"gemini: \${SUM:0:80}\" ] && [ \"\$(( \$(tcalls gemini) - g0 ))\" = 1 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(mulast '[.route, .route_fallback] | join(\" \")')\" = 'gemini-flash true' ]"
check "...and it is left alone for a few minutes: the next pick skips it, and why says so" "mroute \"$SUM\" --tools none --runs all | jq -e '.name == \"gemini-flash\" and (.why | test(\"ollama was left out: its last call failed\"))' >/dev/null"
echo limit > "$MFX/mode-gemini"; echo fail > "$MFX/mode-agy"; n0=$(tcalls claude)
out=$(JC ask -p "$SUM" --tools "" </dev/null); rc=$?
check "every other tool fails: Claude answers, as before, and the usage line says so" "[ $rc = 0 ] && [ \"\$out\" = ok ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ \"\$(mulast '[.route, .engine, .route_fallback] | join(\" \")')\" = 'fast claude true' ] && [ \"\$(mmodel)\" = claude-haiku-5-5 ]"
check "...a tool that said its own limit was reached rests for an hour, all its models with it; one that just failed, a few minutes" "JM list --json | jq -e '([.models[] | select(.engine == \"gemini\") | (.available | not) and (.why | test(\"its own limit was reached\"))] | all) and (.models[] | select(.name == \"agy\") | (.available | not) and (.why | test(\"its last call failed\")))' >/dev/null && [ ! -e '$HR/.local/state/jarvis/limited' ]"
tclear
# asked for by name
out=$(JC mine -p "$HARD" --model codex --tools "" </dev/null); rc=$?
check "a call that names one of your tools gets it, whatever the task" "[ $rc = 0 ] && [ \"\$out\" = \"codex: $HARD\" ] && [ \"\$(mulast '[.route, .routed_from] | join(\" \")')\" = 'codex codex' ]"
echo signin > "$MFX/mode-codex"; n0=$(tcalls claude)
out=$(JC mine -p "$HARD" --model codex --tools "" </dev/null 2> "$T/tools-named.err"); rc=$?
check "...and when it fails, the failure: what was meant for it is never sent to another model" "[ $rc = 1 ] && [ -z \"\$out\" ] && grep -q 'codex: codex stopped with an error (1): Not logged in' '$T/tools-named.err' && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(mulast '[.route, .ok] | join(\" \")')\" = 'codex false' ]"
tclear; n0=$(tcalls claude); c0=$(tcalls codex)
out=$(JC mine -p "$HARD" --model codex --allowedTools Read </dev/null 2> "$T/tools-named2.err"); rc=$?
check "...a call that names one and needs tools is refused in words, not handed to Claude under another model's name" "[ $rc = 2 ] && grep -q 'codex only reads a prompt and answers' '$T/tools-named2.err' && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(( \$(tcalls codex) - c0 ))\" = 0 ]"

# ---- while Claude is at its usage limit
tclear; limit_now; n0=$(tcalls claude)
out=$(JC brief-say -p "What's the capital of Portugal?" --model claude-haiku-5-5 --tools "" </dev/null); rc=$?
check "Claude at its limit: a call that only needs an answer goes to another model instead of waiting, and the usage line says it spilled" "[ $rc = 0 ] && [ \"\$out\" = \"local: What's the capital of Portugal?\" ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(mulast '[.route, .spill, .routed_from] | join(\" \")')\" = 'ollama true claude-haiku-5-5' ]"
out=$(JC ask -p "$HARD" --tools "" </dev/null); rc=$?
check "...heavy work too, on the strongest of the others rather than not at all" "[ $rc = 0 ] && [ \"\$out\" = \"codex: $HARD\" ] && [ \"\$(mulast '[.route, .spill, .tier] | join(\" \")')\" = 'codex true complex' ]"
JC do:voice -p "rules... JOB: tidy my Downloads" --model claude-opus-5-6 --permission-mode acceptEdits --allowedTools Read Edit </dev/null > /dev/null 2> "$T/tools-limit.err"; rc1=$?
JC agent:shop -p "$SUM" --model claude-opus-5-6 --tools "" </dev/null >/dev/null 2>&1; rc2=$?
check "...a call that needs tools still waits for Claude (exit 75), and so does a pinned agent" "[ $rc1 = 75 ] && grep -q 'usage limit until' '$T/tools-limit.err' && [ $rc2 = 75 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ]"
jq '.spill = false' "$MJF" > "$MJF.n" && mv "$MJF.n" "$MJF"; JC ask -p "$SUM" --tools "" </dev/null >/dev/null 2>&1; rc1=$?
jq 'del(.spill)' "$MJF" > "$MJF.n" && mv "$MJF.n" "$MJF"; JM set routing off >/dev/null; JC ask -p "$SUM" --tools "" </dev/null >/dev/null 2>&1; rc2=$?; JM set routing on >/dev/null
check "...\"spill\": false, or routing off: every call waits, as before" "[ $rc1 = 75 ] && [ $rc2 = 75 ]"
echo fail > "$MFX/chat.jsonl.mode"; for f in codex gemini; do echo fail > "$MFX/mode-$f"; done; echo fail > "$MFX/mode-agy"
JC ask -p "$SUM" --tools "" </dev/null >/dev/null 2>&1; rc=$?
check "...and when none of the others can take it either, it waits (exit 75)" "[ $rc = 75 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ]"
tclear; limit_now; JM local on --model tiny --url "$TURL" >/dev/null; JM give ollama nothing >/dev/null
out=$(JC ask -p "What's the capital of Portugal?" --model claude-haiku-5-5 --tools "" </dev/null); rc=$?
check "...a local model run through Claude Code takes such a call at the limit too: that run goes to its server, not to Anthropic" "[ $rc = 0 ] && [ \"\$out\" = ok ] && [ \"\$(mlast .base)\" = '$TURL' ] && [ \"\$(mmodel)\" = tiny ] && [ \"\$(mulast '[.route, .spill] | join(\" \")')\" = 'local true' ]"
JM local off >/dev/null
tclear; echo claude-limit > "$MFX/mode"; n0=$(tcalls claude)
out=$(JC ask -p "What's the capital of Portugal?" --tools "" </dev/null); rc=$?
check "Claude reaches its limit on this very call: the answer comes from another model, and the limit is written down for the calls after it" "[ $rc = 0 ] && [ \"\$out\" = \"gemini: What's the capital of Portugal?\" ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ -s '$HR/.local/state/jarvis/limited' ] && [ \"\$(mulast '[.route, .spill] | join(\" \")')\" = 'gemini-flash true' ]"
tclear; JM give ollama anything >/dev/null

# ---- asking the layer yourself, and seeing what it saved
JM set routing off >/dev/null; n0=$(tcalls claude)
out=$(MR "$MB/jarvis-models" ask "$SUM" </dev/null); rc=$?
check "jarvis-models ask: whichever model fits answers, whatever routing is set to" "[ $rc = 0 ] && [ \"\$out\" = \"local: \${SUM:0:80}\" ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(mulast '[.feature, .route] | join(\" \")')\" = 'ask ollama' ]"
out=$(printf 'diff --git a/x b/x\n' | MR "$MB/jarvis-models" ask --model codex --system "Be strict." "Review this diff"); rc=$?; out2=${out#codex: }
check "...--model names one, --system says how to answer, and text on stdin goes after the question" "[ $rc = 0 ] && [ \"\$out\" = 'codex: Be strict.

Review this diff

diff --git a/x b/x' ] && [ \"\$(tlast codex .stdin)\" = \"\$out2\" ]"
out=$(MR "$MB/jarvis-models" ask --model fast "$SUM" </dev/null); rc=$?
check "...a Claude model by its name here runs through Claude Code, without tools" "[ $rc = 0 ] && [ \"\$out\" = ok ] && [ \"\$(mmodel)\" = claude-haiku-5-5 ] && [ \"\$(mlast '.args | index(\"--tools\") as \$i | .[\$i + 1]')\" = '' ]"
check "...--why only says which model would get it" "MR '$MB/jarvis-models' ask --why \"$SUM\" </dev/null | grep -q '^Model: ollama' && ! MR '$MB/jarvis-models' ask </dev/null >/dev/null 2>&1"
JM set routing on >/dev/null
out=$(printf '%s' "$SUM" | JM run gemini-flash); out2=$(printf '%s' "$SUM" | JM run gemini-flash --json | jq -r '[.ok, .engine, .model, .in] | join(" ")')
check "run <name>: that model, the prompt on stdin; --json for programs; a Claude model is pointed to ask" "[ \"\$out\" = \"gemini: \${SUM:0:80}\" ] && [ \"\$out2\" = 'true gemini flash 12' ] && ! echo hi | JM run fast > '$T/tools-run.txt' 2>&1 && grep -q 'jarvis-models ask --model fast' '$T/tools-run.txt' && [ \"\$(echo hi | JM run nosuch --json | jq -r .ok)\" = false ]"
JM test codex > "$T/tools-test.txt" 2>&1; rc1=$?; echo signin > "$MFX/mode-codex"; rm -f "$HR/.local/state/jarvis/models-reach.json"; JM test codex > "$T/tools-test2.txt" 2>&1; rc2=$?; tclear
check "test <name> makes one small call: it answers, or it says what is wrong and what to do (sign in)" "[ $rc1 = 0 ] && grep -q 'codex: default (codex) ✓ answered' '$T/tools-test.txt' && [ $rc2 = 1 ] && grep -q '✗ codex stopped with an error (1): Not logged in' '$T/tools-test2.txt' && grep -q 'run codex once in a terminal and sign in' '$T/tools-test2.txt'"
JM savings > "$T/tools-savings.txt" 2>&1
check "savings: how many calls never touched Claude, by model, and how many of those ran while Claude was at its limit" "grep -Eq '^Last 7 days: [0-9]+ calls by Jarvis' '$T/tools-savings.txt' && grep -Eq '^  [0-9]+ never touched Claude:' '$T/tools-savings.txt' && grep -Eq 'ollama \\(on this computer\\) +[0-9]+ calls, about [0-9,]+ tokens' '$T/tools-savings.txt' && grep -Eq 'codex +[0-9]+ calls' '$T/tools-savings.txt' && grep -Eq '^  4 of those ran while Claude was at its usage limit' '$T/tools-savings.txt' && [ \"\$(JM savings --json | jq -r '.at_the_limit')\" = 4 ]"
check "the usage log still reads with these lines in it, and log shows where a call went" "MR '$MB/jarvis-stats' --json all | jq -e '.claudeCalls > 10 and .elsewhereCalls > 10 and .elsewhereCalls < .claudeCalls' >/dev/null && JM log 80 | grep -Eq 'ask +simple summarise +ollama \\(the call named no model\\)'"
check "doctor's line counts the other models" "JM doctor > '$T/tools-doctor.txt'; grep -q '^routing on; 5 other models connected (codex, gemini-flash, gemini-pro, agy, ollama)\$' '$T/tools-doctor.txt'"
JM rule eod gemini-pro >/dev/null; JM disconnect gemini-pro > "$T/tools-disc3.txt" 2>&1
check "disconnect takes the model out, with the rules that named it" "jq -e '(.models | has(\"gemini-pro\") | not) and (.features | has(\"eod\") | not)' '$MJF' >/dev/null && grep -q 'gemini-pro is disconnected' '$T/tools-disc3.txt'"
kill "$TSRV" 2>/dev/null; wait "$TSRV" 2>/dev/null
out=$(JC ask -p "$SUM" --tools "" </dev/null); rc=$?
check "the server on this computer is gone: the next choice takes the call, and why says it was left out" "[ $rc = 0 ] && [ \"\$out\" = \"gemini: \${SUM:0:80}\" ] && mroute \"$SUM\" --tools none --runs all | jq -e '.why | test(\"ollama was left out: (nothing answers at|its last call failed)\")' >/dev/null"
tclear

# ---- JARVIS_AGY_FEATURES: route selected features (voice commands, look, etc.) straight to agy with tools, even at Claude's limit
limit_now; n0=$(tcalls claude); a0=$(tcalls agy)
out=$(MR env JARVIS_AGY_FEATURES="voice:*,look,whereami,do:voice" "$MB/jarvis-claude" voice:wake -p "turn volume to 50" --model claude-haiku-5-5 --tools Bash Read --allowedTools "Bash(wpctl:*)" "Read" --append-system-prompt "Short reply." </dev/null); rc=$?
check "JARVIS_AGY_FEATURES: matching voice call runs via agy with permissions even while Claude is at its limit" "[ $rc = 0 ] && [[ \"\$out\" == agy:* ]] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(( \$(tcalls agy) - a0 ))\" = 1 ] && [ \"\$(tlast agy '.args | index(\"--dangerously-skip-permissions\") != null')\" = true ] && [ \"\$(tlast agy '.args | index(\"--model\") as \$i | .[\$i+1]')\" = gemini-4-hydrogen-low ] && [ \"\$(mulast '[.feature, .engine, .model, .ok] | join(\" \")')\" = 'voice:wake agy gemini-4-hydrogen-low true' ]"
out=$(MR env JARVIS_AGY_FEATURES="voice:*,whereami" "$MB/jarvis-claude" whereami -p "recap" --model claude-haiku-5-5 --tools "" </dev/null); rc=$?
check "...a text-only feature (--tools \"\") runs via agy without --dangerously-skip-permissions" "[ $rc = 0 ] && [ \"\$(tlast agy '.args | index(\"--dangerously-skip-permissions\") == null')\" = true ]"
out=$(MR env JARVIS_AGY_FEATURES="voice:*,do:voice" "$MB/jarvis-claude" do:voice -p "research" --model claude-opus-5-6 --allowedTools "WebSearch" </dev/null); rc=$?
check "...an opus job maps to gemini-4-neon-high" "[ $rc = 0 ] && [ \"\$(tlast agy '.args | index(\"--model\") as \$i | .[\$i+1]')\" = gemini-4-neon-high ]"
tclear; n0=$(tcalls claude); a0=$(tcalls agy)
out=$(MR env JARVIS_AGY_FEATURES="voice:*" "$MB/jarvis-claude" agent:app -p "check" --model claude-opus-5-6 --tools Bash </dev/null); rc=$?
check "...a non-matching feature stays on Claude" "[ $rc = 0 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ \"\$(( \$(tcalls agy) - a0 ))\" = 0 ]"
n0=$(tcalls claude); a0=$(tcalls agy)
out=$(MR env JARVIS_AGY_FEATURES="voice:*" "$MB/jarvis-claude" voice:wake --resume sess-1 -p "hi" </dev/null); rc=$?
check "...a resumed Claude session stays on Claude even if its feature matches" "[ $rc = 0 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ \"\$(( \$(tcalls agy) - a0 ))\" = 0 ]"
tclear

# ---- jarvis-do --engine codex: ChatGPT does a code job in the repository, in codex's sandbox; Jarvis commits its work
cp "$KIT/modules/core/home/.local/bin/jarvis-jobs" "$MB/"; CR=$T/codex-repo; rm -rf "$CR"; mkdir -p "$CR"
git -C "$CR" init -q -b main; echo one > "$CR/a.txt"; git -C "$CR" add -A; git -C "$CR" -c user.name=Sam -c user.email=sam@example.com commit -qm first
CDO() { MR "$MB/jarvis-do" --quiet --wait "$@" 2>"$T/codex-do.err"; }
cjob() { jq -r "$2" "$HR/.local/share/jarvis/jobs/$1/job.json"; }
n0=$(tcalls claude); : > "$MFX/codex.jsonl"
cid=$(CDO --engine codex --cwd "$CR" "Add the missing file"); rc=$?
check "jarvis-do --engine codex: codex does the job in the repository, in its workspace sandbox, with no Claude call" "[ $rc = 0 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(tcalls codex)\" = 1 ] && [ \"\$(tlast codex '.args | map(select(test(\"answer.txt\$\") | not)) | join(\" \")')\" = \"exec --skip-git-repo-check --ephemeral --sandbox workspace-write -C \$(cd '$CR' && pwd -P) --json -o -\" ] && tlast codex .stdin | grep -q \"Don't commit\" && ! tlast codex .stdin | grep -q 'jarvis-approve'"
check "...its work is committed for it on the job's own branch, and the checkout is back where it was" "[ \"\$(git -C '$CR' branch --show-current)\" = main ] && [ ! -e '$CR/codex-was-here.txt' ] && [ \"\$(git -C '$CR' show \"jarvis/$cid:codex-was-here.txt\")\" = 'made by codex' ] && [ \"\$(git -C '$CR' log -1 --format=%s \"jarvis/$cid\")\" = 'Add the missing file' ] && [ -z \"\$(git -C '$CR' stash list)\" ]"
check "...the job's record, report, usage line and steps read like any other job's" "[ \"\$(cjob $cid '[.status, .engine, .spoken] | join(\"|\")')\" = 'done|codex|Codex did it.' ] && grep -q '^Changed one file.' '$HR/.local/share/jarvis/jobs/$cid/result.md' && grep -q 'ChatGPT (codex) made the change; Jarvis committed it' '$HR/.local/share/jarvis/jobs/$cid/result.md' && [ \"\$(mulast '[.feature, .route, .engine, .in, .out, .ok] | join(\" \")')\" = 'do:manual codex codex 120 30 true' ] && MR '$MB/jarvis-jobs' log $cid | grep -q '^- ran /bin/sh -lc \"make test\"' && MR '$MB/jarvis-jobs' log $cid | grep -q '^- Tests pass.'"
echo signin > "$MFX/mode-codex"; fid=$(CDO --engine codex --cwd "$CR" "Try again"); tclear
check "...when codex fails the job fails in words, nothing is committed and Claude isn't called instead" "[ \"\$(cjob $fid .status)\" = failed ] && grep -q 'Not logged in' '$HR/.local/share/jarvis/jobs/$fid/result.md' && [ \"\$(git -C '$CR' rev-parse \"jarvis/$fid\")\" = \"\$(git -C '$CR' rev-parse main)\" ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ] && [ \"\$(mulast '[.engine, .ok] | join(\" \")')\" = 'codex false' ]"
c0=$(tcalls codex)
CDO --engine codex "Research something" >/dev/null; r1=$?; e1=$(cat "$T/codex-do.err")
CDO --engine codex --cwd "$CR" --read-only "Look around" >/dev/null; r2=$?; e2=$(cat "$T/codex-do.err")
CDO --engine gpt --cwd "$CR" "x" >/dev/null; r3=$?
check "...refused before anything starts: a job outside a git repository, a narrow job (rules for Claude's tools), an engine it doesn't know" "[ '$r1 $r2 $r3' = '2 2 2' ] && echo '$e1' | grep -q 'only takes a code job in a git repository' && echo \"$e2\" | grep -q 'rules for Claude' && [ \"\$(( \$(tcalls codex) - c0 ))\" = 0 ]"
touch "$HR/.local/state/jarvis/paused"; pid_=$(CDO --engine codex --cwd "$CR" "While paused"); rm -f "$HR/.local/state/jarvis/paused"
check "...the pause switch holds for it too: skipped, codex never started" "[ \"\$(cjob $pid_ .status)\" = skipped ] && [ \"\$(( \$(tcalls codex) - c0 ))\" = 0 ]"
printf 'JARVIS_USER_NAME="Sam"\nJARVIS_DO_ENGINE="codex"\n' > "$HR/.config/jarvis/kit.env"; n0=$(tcalls claude); c0=$(tcalls codex)
sid_=$(CDO --cwd "$CR" "From the setting"); nid=$(CDO "Research the cheapest train"); rid=$(CDO --cwd "$CR" --read-only "Only look"); kid=$(CDO --engine claude --cwd "$CR" "Keep this one on Claude")
check "JARVIS_DO_ENGINE=codex (kit.env): a code job in a repository goes to codex without the option; research, a narrow job and --engine claude stay on Claude" "[ \"\$(cjob $sid_ '[.status, .engine] | join(\" \")')\" = 'done codex' ] && [ \"\$(( \$(tcalls codex) - c0 ))\" = 1 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 3 ] && [ \"\$(cjob $nid '.engine // \"claude\"')\" = claude ] && [ \"\$(cjob $rid '.engine // \"claude\"')\" = claude ] && [ \"\$(cjob $kid '.engine // \"claude\"')\" = claude ]"
JM disconnect codex >/dev/null; c0=$(tcalls codex); n0=$(tcalls claude)
did=$(CDO --cwd "$CR" "Codex is gone"); CDO --engine codex --cwd "$CR" "Asked for by name" >/dev/null; r4=$?
check "...with ChatGPT not connected the setting changes nothing (Claude does it), and asking for it by name says how to connect it" "[ \"\$(cjob $did '.engine // \"claude\"')\" = claude ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ \"\$(( \$(tcalls codex) - c0 ))\" = 0 ] && [ $r4 = 2 ] && grep -q 'jarvis-models connect codex' '$T/codex-do.err'"
printf 'JARVIS_USER_NAME="Sam"\n' > "$HR/.config/jarvis/kit.env"; tclear
