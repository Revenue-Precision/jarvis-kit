# shellcheck shell=bash
# tests/models-agent.sh — sourced by tests/run.sh right after tests/models-tools.sh (uses HR, MB, MFX, MJF, MR, JM, JC,
# mset, mroute, mlast, mmodel of tests/models.sh and CDO, cjob, CR, tcalls, tclear of tests/models-tools.sh).
# A model Claude Code runs on another provider's server (jarvis-models connect <provider> --agent): it reads the code,
# edits files and uses tools like a Claude model, needs a key, is paid per use, is never picked by the router itself,
# and says how Claude Code may act there when nobody is asked (a mode, the sandbox, what is allowed and what never is).
# And a review (jarvis-models review): such a model, or any other Claude Code runs, reads one project, handed over as
# a copy without its keys, and nothing else.
# `claude` is the stand-in that writes down what it was given; the provider's server, where one is asked, is the small
# web server of tests/models/. Nothing here reaches a provider or the network, and the key is not a real one.
AKEY=not-a-real-key
aenv() { printf 'JARVIS_USER_NAME="Sam"\n%s' "${1:-}" > "$HR/.config/jarvis/kit.env"; }
aargs() { jq -c '.args // []' <<<"$1"; }                      # the extra options of a route answer
abox() { jq -r '(.args // []) as $a | ($a | index("--settings")) as $i | if $i == null then "{}" else $a[$i + 1] end' <<<"$1"; }   # ...its sandbox settings
mset "set routing on"; tclear; aenv

# ---- connecting one
MR env -u DEEPSEEK_API_KEY "$MB/jarvis-models" connect deepseek --agent > "$T/agent-none.txt" 2>&1; rc0=$?
check "connect --agent needs the model's name, and writes nothing without it" "[ $rc0 != 0 ] && grep -q 'Say which of its models: jarvis-models connect deepseek --agent --model NAME' '$T/agent-none.txt' && jq -e '.models | has(\"deepseek\") | not' '$MJF' >/dev/null"
MR env -u DEEPSEEK_API_KEY "$MB/jarvis-models" connect deepseek --agent --model ds-pro --small-model ds-flash > "$T/agent-on.txt" 2>&1; rc=$?
check "connect deepseek --agent: Claude Code is pointed at that provider's server, with tools, paid per use, its key in the provider's variable" "[ $rc = 0 ] && jq -e '.models.deepseek | .engine == \"local\" and .provider == \"deepseek\" and .model == \"ds-pro\" and .small_model == \"ds-flash\" and .url == \"https://api.deepseek.com/anthropic\" and .tools == true and .cost == \"metered\" and .key_env == \"DEEPSEEK_API_KEY\"' '$MJF' >/dev/null"
check "...as shipped it edits files in the folder of the call and runs commands inside the sandbox, and it says so, with how to use it and that what it reads goes to that provider" "jq -e '.models.deepseek | .permission_mode == \"acceptEdits\" and .sandbox == true and (has(\"allow\") | not)' '$MJF' >/dev/null && grep -q 'It needs an API key: jarvis-models key deepseek' '$T/agent-on.txt' && grep -q 'jarvis-do --model deepseek' '$T/agent-on.txt' && grep -q 'goes to that provider, and it is paid per use' '$T/agent-on.txt' && grep -q 'inside the sandbox' '$T/agent-on.txt'"
check "...without a key it isn't ready, and why says so" "MR env -u DEEPSEEK_API_KEY '$MB/jarvis-models' list --json | jq -e '.models[] | select(.name == \"deepseek\") | (.available | not) and (.why | test(\"no API key yet\")) and .key == \"\"' >/dev/null"
aenv "DEEPSEEK_API_KEY=\"$AKEY\""$'\n'
check "...with the key in kit.env it is ready; list --json says it is not on this computer, paid per use, and whose server it is" "JM list --json | jq -e '.models[] | select(.name == \"deepseek\") | .available and (.here | not) and .cost == \"metered\" and .provider == \"deepseek\" and .key == \"env\" and .tools' >/dev/null"
check "...list in words keeps it apart from the model on this computer, and doctor counts it with your other models" "JM list > '$T/agent-list.txt' && grep -A3 \"Run by Claude Code on a provider's server\" '$T/agent-list.txt' | grep -q 'deepseek .*ds-pro (deepseek, through Claude Code)' && ! grep -q 'deepseek takes' '$T/agent-list.txt' && JM doctor | grep -q '1 other model connected (deepseek)'"
check "...connect --json (Jarvis Chat's Settings) has it under its provider, not with the models on this computer" "JM connect --json | jq -e '([.tools[] | select(.tool == \"deepseek\") | .models[].name] == [\"deepseek\"]) and ([.local[].name] | index(\"deepseek\") == null)' >/dev/null"
check "...a tool that isn't a provider with a key is refused, and so is an address on this computer" "! JM connect codex --agent --model x >/dev/null 2>&1 && jq -e '.models | has(\"codex\") | not' '$MJF' >/dev/null && ! JM connect ollama --agent --model x >/dev/null 2>&1 && ! JM connect api --agent --url http://127.0.0.1:9 --model x > '$T/agent-here.txt' 2>&1 && grep -q 'That address is on this computer' '$T/agent-here.txt' && ! JM connect api --agent --model x > '$T/agent-nourl.txt' 2>&1 && grep -q 'speaks the Anthropic Messages API' '$T/agent-nourl.txt'"

# ---- the router never sends work there by itself
a1=$(mroute "Summarise this: the meeting moved." --tools none | jq -r '.name'); a2=$(mroute "Fix the failing test in the importer" --tools some --feature do:voice | jq -r '.name')
a3=$(mroute "Summarise this: the meeting moved." --tools none --runs all --without claude | jq -r '[.name, .engine] | join("|")')
a4=$(mroute "Summarise this: the meeting moved." --tools none --engine local | jq -r '.name')
check "no call goes there by itself: not a simple one, not a job with tools, not while Claude is at its limit, not one kept to the models on this computer" "[ '$a1' = fast ] && [ '$a2' != deepseek ] && [ '$a3' != 'deepseek|local' ] && [ '$a4' != deepseek ]"

# ---- a call that names it gets it, with how Claude Code may act there
ar=$(mroute "Fix the failing test in the importer" --tools some --feature do:voice --asked deepseek --permission-mode auto)
check "a call that names it gets it: Claude Code's environment points at the provider, with your key, and the lighter model for the small requests" "jq -e '.name == \"deepseek\" and .engine == \"local\" and .model == \"ds-pro\" and .changed and .env.ANTHROPIC_BASE_URL == \"https://api.deepseek.com/anthropic\" and .env.ANTHROPIC_AUTH_TOKEN == \"$AKEY\" and .env.ANTHROPIC_API_KEY == \"\" and .env.ANTHROPIC_MODEL == \"ds-pro\" and .env.ANTHROPIC_DEFAULT_HAIKU_MODEL == \"ds-flash\" and .env.CLAUDE_CODE_SUBAGENT_MODEL == \"ds-pro\" and (.why | test(\"asks for deepseek by name\"))' <<<'$ar' >/dev/null"
check "...a call in the mode \"auto\" (nothing could check it there) gets the model's own way: its mode, and commands that run by themselves inside the sandbox" "[ \"\$(aargs '$ar' | jq -r '.[0:2] | join(\" \")')\" = '--permission-mode acceptEdits' ] && abox '$ar' | jq -e '.sandbox | .enabled and .autoAllowBashIfSandboxed and (.allowUnsandboxedCommands | not) and .failIfUnavailable and .network.strictAllowlist and (.network.allowedDomains == []) and (.filesystem.denyRead | index(\"~/.config/jarvis\") != null)' >/dev/null"
check "...and with the sandbox the tools that read files are kept out of the kit's keys and the usual places of others, whatever the call allows" "aargs '$ar' | jq -e '(index(\"--disallowedTools\") as \$i | .[\$i + 1:]) as \$no | (\$no | index(\"Read(~/.config/jarvis/**)\") != null) and (\$no | index(\"Read(~/.ssh/**)\") != null) and (\$no | index(\"Read(~/.claude/settings.json)\") != null) and (\$no | index(\"Read(**/.env)\") != null)' >/dev/null && [ \"\$(mroute 'Fix it' --asked deepseek --permission-mode acceptEdits | jq -r '.args | index(\"Read(~/.config/jarvis/**)\") != null')\" = true ]"
ar2=$(mroute "Fix the failing test in the importer" --tools some --feature do:voice --asked deepseek --permission-mode acceptEdits)
ar3=$(mroute "Look at the importer" --tools some --feature do:voice --asked deepseek --permission-mode default)
check "...a call that names its own mode keeps it: no mode and nothing allowed are added, and its commands go inside the sandbox. A job that accepts edits still has them run by themselves there; a stricter call doesn't" "[ \"\$(aargs '$ar2' | jq -r 'index(\"--permission-mode\") == null and index(\"--allowedTools\") == null')\" = true ] && abox '$ar2' | jq -e '.sandbox | .enabled and .autoAllowBashIfSandboxed and (.allowUnsandboxedCommands | not)' >/dev/null && [ \"\$(aargs '$ar3' | jq -r 'index(\"--permission-mode\") == null')\" = true ] && abox '$ar3' | jq -e '.sandbox.autoAllowBashIfSandboxed | not' >/dev/null"
jq '.models.deepseek += {allow: ["mcp__board", "Bash(gh pr view:*)"], deny: ["mcp__vault"], sandbox: {network: {allowedDomains: ["github.com"]}}}' "$MJF" > "$MJF.tmp" && mv "$MJF.tmp" "$MJF"
ar=$(mroute "Fix the failing test in the importer" --tools some --asked deepseek); ar2=$(mroute "Fix the failing test in the importer" --tools some --asked deepseek --permission-mode acceptEdits)
check "\"allow\", \"deny\" and your own sandbox settings in models.json: what you allow is added for a call that leaves it to the model, what you deny holds for every call, and your settings are laid over the kit's" "aargs '$ar' | jq -e '(index(\"--allowedTools\") as \$i | .[\$i + 1:\$i + 3] == [\"mcp__board\", \"Bash(gh pr view:*)\"]) and (index(\"--disallowedTools\") as \$i | .[\$i + 1:] | index(\"mcp__vault\") != null)' >/dev/null && abox '$ar' | jq -e '.sandbox | (.network.allowedDomains == [\"github.com\"]) and .network.strictAllowlist and .enabled and (.filesystem.denyRead | length > 0)' >/dev/null && aargs '$ar2' | jq -e '(index(\"--allowedTools\") == null) and (index(\"--disallowedTools\") as \$i | .[\$i + 1:] | index(\"mcp__vault\") != null)' >/dev/null"
check "explain says in words where it runs and that what it reads goes there" "printf 'Fix the importer' | JM explain --asked deepseek --tools some | grep -q \"Claude Code runs it on deepseek's server (https://api.deepseek.com/anthropic): the prompt, and what it reads while it works, go there. It is paid per use.\""
JM rule 'do:research' deepseek >/dev/null
check "a rule of yours sends a feature there, tools and all; other features stay where they were" "[ \"\$(mroute 'Look into the importer and fix it' --tools some --feature do:research | jq -r .name)\" = deepseek ] && [ \"\$(mroute 'Look into the importer and fix it' --tools some --feature do:voice | jq -r .name)\" != deepseek ]"
JM rule 'do:research' none >/dev/null
check "a model on this computer is as it was: nothing more is said about how Claude Code may act" "JM local on --model tiny --url http://127.0.0.1:9 >/dev/null 2>&1; mroute 'hi' --asked local | jq -e '.name == \"local\" and (has(\"args\") | not) and .env.ANTHROPIC_AUTH_TOKEN == \"local\"' >/dev/null; r=\$?; JM local off >/dev/null; [ \$r = 0 ]"
check "...and switching the model on this computer off or on never touches the provider's" "jq -e '.models.deepseek.enabled != false and .models.local.enabled == false' '$MJF' >/dev/null"

# ---- jarvis-claude: the call reaches Claude Code with the provider's address and the extra options last
: > "$MFX/claude.jsonl"
JC do:voice -p "Fix the failing test in the importer" --model deepseek --permission-mode auto --allowedTools Read Edit </dev/null > "$T/agent-jc.out" 2>&1; rc=$?
check "jarvis-claude, a call that names it: Claude Code gets the provider's model, address and key" "[ $rc = 0 ] && [ \"\$(mmodel)\" = ds-pro ] && [ \"\$(mlast '[.base, .token, .key, .model_env, .haiku_env] | join(\"|\")')\" = 'https://api.deepseek.com/anthropic|$AKEY||ds-pro|ds-flash' ]"
check "...and how it may act there comes after the call's own options, so it is what Claude Code takes (the last mode wins)" "mlast '.args' | jq -e '(. as \$a | [range(length) | select(\$a[.] == \"--permission-mode\") | \$a[. + 1]] == [\"auto\", \"acceptEdits\"]) and (index(\"--settings\") > index(\"--allowedTools\")) and (index(\"mcp__vault\") > index(\"--disallowedTools\")) and (index(\"Read(~/.config/jarvis/**)\") > index(\"--disallowedTools\"))' >/dev/null"
check "...the usage line says which model took it" "[ \"\$(mulast '[.route, .routed_model, .engine] | join(\" \")')\" = 'deepseek ds-pro local' ]"
JC do:voice -p "Say hello" --model deepseek --tools "" </dev/null >/dev/null 2>&1
check "...a call that only answers gets none of them (it has no tools to rule on, and stays lean)" "mlast '.args' | jq -e '(index(\"--settings\") == null) and (index(\"--permission-mode\") == null) and (index(\"--strict-mcp-config\") != null)' >/dev/null && [ \"\$(mlast .base)\" = https://api.deepseek.com/anthropic ]"
tclear

# ---- jarvis-do --model
n0=$(tcalls claude)
did=$(CDO --model deepseek --cwd "$CR" "Fix the failing test in the importer"); rc=$?
check "jarvis-do --model NAME: the job runs on that model, through the router even with routing as it is, and its record says which" "[ $rc = 0 ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 1 ] && [ \"\$(mmodel)\" = ds-pro ] && [ \"\$(mlast .base)\" = https://api.deepseek.com/anthropic ] && [ \"\$(cjob $did '[.status, .model] | join(\" \")')\" = 'done deepseek' ] && [ \"\$(cjob $did '.opts | index(\"--model\") as \$i | .[\$i + 1]')\" = deepseek ]"
check "...the job keeps its own mode and its own list of tools; it only gets narrower (commands inside the sandbox, what the model is never allowed)" "mlast '.args' | jq -e '(. as \$a | [range(length) | select(\$a[.] == \"--permission-mode\") | \$a[. + 1]] == [\"acceptEdits\"]) and (. as \$a | index(\"--settings\") as \$i | \$a[\$i + 1] | fromjson | .sandbox | .enabled and (.allowUnsandboxedCommands | not) and (.filesystem.denyRead | index(\"~/**/.env\") != null)) and (index(\"mcp__vault\") != null) and (index(\"Read(~/.config/jarvis/**)\") != null) and (index(\"mcp__board\") == null)' >/dev/null"
JM set routing off >/dev/null; n0=$(tcalls claude)
oid=$(CDO --model deepseek --cwd "$CR" "With routing off"); fid=$(CDO --model fast --cwd "$CR" "On the light Claude model")
check "...with routing off too; and a Claude model named this way is run exactly as named, whatever the router would pick" "[ \"\$(cjob $oid .status)\" = done ] && [ \"\$(( \$(tcalls claude) - n0 ))\" = 2 ] && [ \"\$(tail -2 '$MFX/claude.jsonl' | head -1 | jq -r .base)\" = https://api.deepseek.com/anthropic ] && [ \"\$(mmodel)\" = claude-haiku-5-5 ] && [ \"\$(mlast .base)\" = '' ] && mlast '.args' | jq -e 'index(\"--settings\") == null' >/dev/null"
JM set routing on >/dev/null; n0=$(tcalls claude)
CDO --model nope --cwd "$CR" "x" >/dev/null; r1=$?; cp "$T/codex-do.err" "$T/agent-e1.txt"
JM connect openai --model gpt-test >/dev/null 2>&1; CDO --model openai --cwd "$CR" "x" >/dev/null; r2=$?; cp "$T/codex-do.err" "$T/agent-e2.txt"; JM disconnect openai >/dev/null 2>&1
CDO --engine codex --model deepseek --cwd "$CR" "x" >/dev/null; r3=$?
check "...refused before anything starts: a name that isn't one of your models, one that only answers a prompt, and together with --engine codex" "[ '$r1 $r2 $r3' = '2 2 2' ] && grep -q 'no model called nope' '$T/agent-e1.txt' && grep -q 'only reads a prompt and answers' '$T/agent-e2.txt' && [ \"\$(( \$(tcalls claude) - n0 ))\" = 0 ]"

# ---- test, code, give, disconnect
python3 "$MFX/server.py" "$MFX/port3" & ASRV=$!
for _ in $(seq 50); do [ -s "$MFX/port3" ] && break; sleep 0.1; done; AURL="http://127.0.0.1:$(cat "$MFX/port3" 2>/dev/null)"
jq --arg u "$AURL" '.models.deepseek += {url: $u, model: "tiny", small_model: "tiny"}' "$MJF" > "$MJF.tmp" && mv "$MJF.tmp" "$MJF"
JM test deepseek > "$T/agent-test.txt" 2>&1; rc=$?
check "test: one small message to each of its models, the way Claude Code sends it, and how it may act by itself" "[ $rc = 0 ] && [ \"\$(grep -c '✓ tiny answered the way Claude Code talks to it' '$T/agent-test.txt')\" = 2 ] && grep -q 'how it may act by itself: acceptEdits, its commands inside the sandbox, no reading of your keys, allowed: mcp__board, Bash(gh pr view:\\*), never: mcp__vault' '$T/agent-test.txt'"
jq '.models.deepseek.model = "gone"' "$MJF" > "$MJF.tmp" && mv "$MJF.tmp" "$MJF"
check "...a model the provider doesn't have fails in words; with no key it says how to give one; tested with the others, no paid call is made" "! JM test deepseek > '$T/agent-test2.txt' 2>&1 && grep -q '✗ gone: no such model there' '$T/agent-test2.txt' && ! MR env -u DEEPSEEK_API_KEY HOME='$HR' sh -c 'printf \"JARVIS_USER_NAME=Sam\\n\" > \"\$HOME/.config/jarvis/kit.env\"; \"$MB/jarvis-models\" test deepseek' > '$T/agent-test3.txt' 2>&1 && grep -q 'jarvis-models key deepseek' '$T/agent-test3.txt'"
aenv "DEEPSEEK_API_KEY=\"$AKEY\""$'\n'
check "...tested with all the others, it is only named: no paid call is made" "JM test 2>/dev/null | grep -q \"deepseek: gone through Claude Code on deepseek's server (jarvis-models test deepseek makes one small call)\""
kill "$ASRV" 2>/dev/null; wait "$ASRV" 2>/dev/null
MR env JARVIS_MODELS_CODE_DRYRUN=1 "$MB/jarvis-models" code deepseek --continue > "$T/agent-code.json" 2>&1; rc=$?
check "code: Claude Code itself on that model, in this folder, with the same rights and whatever options you add; the key is never printed" "[ $rc = 0 ] && jq -e '(.cmd[0:4] == [\"--model\", \"gone\", \"--permission-mode\", \"acceptEdits\"]) and (.cmd[-1] == \"--continue\") and (.cmd | index(\"--settings\") != null) and .env.ANTHROPIC_AUTH_TOKEN == \"<key>\" and .env.ANTHROPIC_BASE_URL == \"$AURL\"' '$T/agent-code.json' >/dev/null && ! grep -q '$AKEY' '$T/agent-code.json'"
JM code > "$T/agent-code-usage.txt" 2>&1; rc0=$?; JM connect openai --model gpt-test >/dev/null 2>&1; JM code openai > "$T/agent-code-answer.txt" 2>&1; rc1=$?; JM disconnect openai >/dev/null 2>&1
check "...a name that isn't yours, none at all, or a model that only answers a prompt is refused in words" "! JM code nope >/dev/null 2>&1 && [ $rc0 = 2 ] && grep -q 'usage: jarvis-models code <name>' '$T/agent-code-usage.txt' && [ $rc1 != 0 ] && grep -q 'openai only reads a prompt and answers' '$T/agent-code-answer.txt'"
check "give is refused (nothing goes there by itself), and it can be switched off and on by name" "! JM give deepseek code > '$T/agent-give.txt' 2>&1 && grep -q 'nothing goes there by itself' '$T/agent-give.txt' && JM local off --name deepseek | grep -q 'deepseek is off: nothing goes to gone.' && [ \"\$(mroute 'Fix it' --asked deepseek | jq -r .why | grep -c 'switched off')\" = 1 ] && JM local on --name deepseek | grep -q 'deepseek is on' && jq -e '.models.deepseek.enabled and .models.deepseek.provider == \"deepseek\"' '$MJF' >/dev/null"
JM connect deepseek --agent --model ds-pro >/dev/null 2>&1
check "connecting it again keeps what you changed: what it may use, what it never may, your sandbox settings" "jq -e '.models.deepseek | .model == \"ds-pro\" and .allow == [\"mcp__board\", \"Bash(gh pr view:*)\"] and .deny == [\"mcp__vault\"] and .sandbox.network.allowedDomains == [\"github.com\"]' '$MJF' >/dev/null"
JM rule 'do:research' deepseek >/dev/null; JM disconnect deepseek > "$T/agent-disc.txt" 2>&1
check "disconnect takes it out, with the rules that named it" "grep -q 'deepseek is disconnected' '$T/agent-disc.txt' && jq -e '(.models | has(\"deepseek\") | not) and ((.features // {}) | to_entries | map(select(.value == \"deepseek\")) | length == 0)' '$MJF' >/dev/null"
aenv; tclear

# ---- review: that model reads one project, handed over as a copy, and nothing else
# The project has what must stay behind: key files, a file with a key inside (made here, so that no such string is in
# the kit), a link to a file outside, a picture, a very large file, a file git ignores.
aenv "DEEPSEEK_API_KEY=\"$AKEY\""$'\n'; JM connect deepseek --agent --model ds-pro >/dev/null 2>&1
RV=$T/review-proj; RVO=$T/review-outside; rm -rf "$RV" "$RVO" "$MFX/seen"; mkdir -p "$RV/src" "$RV/docs" "$RVO"
RKEY="sk-$(printf '0123456789abcdef%.0s' 1 2)"                                     # the shape of a provider's key
rtok() { printf '%s.%s.%s' "$(printf '{"alg":"HS256"}' | base64 | tr -d '=\n' | tr '+/' '-_')" "$(printf '%s' "$1" | base64 | tr -d '=\n' | tr '+/' '-_')" signature0123; }   # a signed token with that body
printf 'def total(prices):\n    return sum(prices)\n' > "$RV/src/cart.py"; printf '# Cart\n' > "$RV/README.md"
printf 'const anon = "%s"\n' "$(rtok '{"role":"anon","iss":"shop"}')" > "$RV/src/web.js"                # public: it stays
printf 'const admin = "%s"\n' "$(rtok '{"iss":"shop","role":"service_role"}')" > "$RV/src/admin.js"     # full rights: it doesn't
printf 'API = "%s"\n' "$RKEY" > "$RV/src/settings.py"
printf 'KEY=1\n' > "$RV/.env"; printf 'x\n' > "$RV/deploy.pem"; printf '*.log\n' > "$RV/.gitignore"; printf 'not for git\n' > "$RV/notes.log"
printf 'outside\n' > "$RVO/private.txt"; ln -s "$RVO/private.txt" "$RV/link.txt"
printf '\x89PNG\r\n' > "$RV/docs/logo.png"; head -c 1100000 /dev/zero | tr '\0' 'a' > "$RV/docs/dump.txt"
git -C "$RV" init -q -b main; git -C "$RV" add -A; git -C "$RV" -c user.name=Sam -c user.email=sam@example.com commit -qm "A cart"
printf 'print("new")\n' > "$RV/new.py"                                             # not in git yet, and not ignored
RVFILES='.gitignore|README.md|new.py|src/cart.py|src/web.js|'

n0=$(tcalls claude); JM review deepseek --cwd "$RV" --dry-run > "$T/review-dry.txt" 2>&1; rc=$?
check "review --dry-run says what that model would be handed, what stays behind and where it goes, and sends nothing" "[ $rc = 0 ] && [ \"\$(tcalls claude)\" = '$n0' ] && grep -q 'gets a copy of .*review-proj: 5 files git tracks' '$T/review-dry.txt' && grep -q 'Left out: 2 key files, by their names (.env, deploy.pem); 2 files with what looks like a key inside (src/admin.js, src/settings.py); 1 file that isn.t text; 1 file over 1 MB (docs/dump.txt); 1 link\\.' '$T/review-dry.txt' && grep -q \"and it runs no commands. What it reads goes to deepseek's server\" '$T/review-dry.txt' && grep -q 'Nothing was sent' '$T/review-dry.txt'"

touch "$MFX/ls"
JM review deepseek --cwd "$RV" "the totals" > "$T/review.out" 2> "$T/review.err"; rc=$?
rvcwd=$(mlast .cwd)
check "review: Claude Code runs that provider's model in a copy of the project, and the review is what is printed" "[ $rc = 0 ] && [ \"\$(cat '$T/review.out')\" = ok ] && grep -q 'gets a copy of' '$T/review.err' && grep -q 'It opened 1 of the 5 files, in [0-9]* seconds\.' '$T/review.err' && [ \"\$(mmodel)\" = ds-pro ] && [ \"\$(mlast '[.base, .token] | join(\"|\")')\" = 'https://api.deepseek.com/anthropic|$AKEY' ]"
check "...the copy has what git tracks and the new files it doesn't ignore: no key file, no file with a key inside, no link, no picture, nothing git ignores" "[ \"\$(mlast .files)\" = '$RVFILES' ]"
check "...it is not the project's own folder, and it is gone when the review is done" "[ -n '$rvcwd' ] && [ '$rvcwd' != '$RV' ] && case '$rvcwd' in '$RV'/*|'$HR'/*) false ;; *) true ;; esac && [ ! -e '$rvcwd' ] && [ -f '$RV/src/cart.py' ]"
check "...there it only reads: the tools that read files, kept to that folder, no commands, no connectors, none of your own Claude setup, and nobody to ask" "mlast '.args' | jq -e '(index(\"--restricted\") != null) and (index(\"--strict-mcp-config\") != null) and (index(\"--safe-mode\") != null) and (index(\"--disable-slash-commands\") != null) and (.[index(\"--tools\") + 1] == \"Read,Glob,Grep\") and (.[index(\"--permission-mode\") + 1] == \"dontAsk\") and (.[index(\"--permission-prompts\") + 1] == \"none\") and (index(\"--no-session-persistence\") != null) and (.[index(\"--output-format\") + 1] == \"stream-json\") and (index(\"--allowedTools\") == null) and (index(\"--add-dir\") == null) and (index(\"--settings\") == null)' >/dev/null"
check "...it is told what to do in the review's own words, with what you asked it to look at; your key is in no argument" "mlast '.args' | jq -e '(.[index(\"-p\") + 1] | test(\"Review the code of this project\") and test(\"Look at this above all: the totals\") and test(\"copy made for the review\")) and (.[index(\"--system-prompt\") + 1] | test(\"You can only read the files here\")) and (join(\" \") | contains(\"$AKEY\") | not)' >/dev/null"
check "...and the usage file has the call, on that model, at no Claude price" "[ \"\$(mulast '[.feature, .route, .engine, (.ok | tostring), (.cost | tostring)] | join(\" \")')\" = 'review:deepseek deepseek local true 0' ]"

# what changed since a branch or a commit
printf 'OLD = "%s"\n' "$RKEY" > "$RV/src/old.py"; git -C "$RV" add -A; git -C "$RV" -c user.name=Sam -c user.email=sam@example.com commit -qm "Old settings"
printf 'OLD = None\n' > "$RV/src/old.py"; printf '\ndef count(prices):\n    return len(prices)\n' >> "$RV/src/cart.py"
git -C "$RV" -c user.name=Sam -c user.email=sam@example.com commit -qam "Count the items"; printf 'More to come.\n' >> "$RV/README.md"; printf 'print("newer")\n' > "$RV/newer.py"
JM review deepseek --cwd "$RV" --base HEAD~1 > "$T/review-base.out" 2> "$T/review-base.err"; rc=$?
check "review --base: it is asked about what changed since then, and finds the commits, the files and the changes in the copy, work that isn't committed too" "[ $rc = 0 ] && grep -q 'It is asked about what changed since HEAD~1: 3 changed files, 1 new file' '$T/review-base.err' && mlast '.args' | jq -e '.[index(\"-p\") + 1] | test(\"Review what changed in this project since HEAD~1\") and test(\".jarvis-review/changes.diff\")' >/dev/null && grep -q 'Count the items' '$MFX/seen/.jarvis-review/changes.md' && grep -q '^- src/old.py' '$MFX/seen/.jarvis-review/changes.md' && grep -q '^- newer.py' '$MFX/seen/.jarvis-review/changes.md' && grep -q '^+def count' '$MFX/seen/.jarvis-review/changes.diff' && grep -q '^+More to come' '$MFX/seen/.jarvis-review/changes.diff'"
check "...a line that was taken out can't carry its key along: that file's changes stay behind" "! grep -q 'sk-' '$MFX/seen/.jarvis-review/changes.diff' && ! grep -rq 'sk-0123' '$MFX/seen'"
n0=$(tcalls claude); JM review deepseek --cwd "$RV" --base nosuch > "$T/review-nobase.txt" 2>&1; rc=$?
check "...a branch git doesn't know is said in words, and nothing is sent" "[ $rc = 1 ] && [ \"\$(tcalls claude)\" = '$n0' ] && grep -q \"git doesn't know nosuch\" '$T/review-nobase.txt'"

# to a file, for a program, and a folder git doesn't know
JM review deepseek --cwd "$RV" --out "$T/review-out.md" --json > "$T/review.json" 2>/dev/null; rc=$?
check "review --out writes the review to that file; --json gives a program the review with what was handed over, what was left out and which files it opened" "[ $rc = 0 ] && [ \"\$(cat '$T/review-out.md')\" = ok ] && jq -e '.ok and .review == \"ok\" and .read == [\"README.md\"] and .steps == 1 and .name == \"deepseek\" and .git and .files == 7 and .leaves_this_computer and (.left_out.keys == [\".env\", \"deploy.pem\"]) and (.left_out.inside == [\"src/admin.js\", \"src/settings.py\"]) and .left_out.links == 1' '$T/review.json' >/dev/null"
RV2=$T/review-plain; rm -rf "$RV2"; mkdir -p "$RV2/node_modules/lib" "$RV2/src"; cp "$RV/src/cart.py" "$RV2/src/"; printf 'KEY=1\n' > "$RV2/prod.env"; printf 'x\n' > "$RV2/node_modules/lib/index.js"
check "a folder git doesn't know: all of it but what is never a project's own code, and still no key file" "JM review deepseek --cwd '$RV2' --dry-run --json | jq -e '(.git | not) and .files == 1 and .folders == {\"src/\": 1} and .left_out.keys == [\"prod.env\"]' >/dev/null"

# who can't, and what can't be handed over
n0=$(tcalls claude)
JM review > "$T/review-usage.txt" 2>&1; r0=$?; JM review nope --cwd "$RV" >/dev/null 2>&1; r1=$?
JM connect openai --model gpt-test >/dev/null 2>&1; JM review openai --cwd "$RV" > "$T/review-answer.txt" 2>&1; r2=$?; JM disconnect openai >/dev/null 2>&1
JM review deepseek --cwd "$HR" > "$T/review-home.txt" 2>&1; r3=$?; JM review deepseek --cwd "$T/no-such-folder" > "$T/review-nofolder.txt" 2>&1; r4=$?
JM review local --cwd "$RV" > "$T/review-notools.txt" 2>&1; r5=$?
check "refused in words, with nothing sent: no name or one that isn't yours, a model that only answers a prompt, one that can't use tools, your whole home folder, a folder that isn't there" "[ '$r0 $r1 $r2 $r3 $r4 $r5' = '2 2 1 1 1 1' ] && [ \"\$(tcalls claude)\" = '$n0' ] && grep -q 'usage: jarvis-models review <name>' '$T/review-usage.txt' && grep -q \"only reads a prompt and answers: it can't open a project's files\" '$T/review-answer.txt' && grep -q 'is not one project' '$T/review-home.txt' && grep -q 'there is no folder' '$T/review-nofolder.txt' && grep -q \"isn't set up to use tools\" '$T/review-notools.txt'"
aenv; JM review deepseek --cwd "$RV" > "$T/review-nokey.txt" 2>&1; r6=$?; aenv "DEEPSEEK_API_KEY=\"$AKEY\""$'\n'
check "...without its key nothing is sent either, and why says how to give one" "[ $r6 = 1 ] && [ \"\$(tcalls claude)\" = '$n0' ] && grep -q \"deepseek can't take it now\" '$T/review-nokey.txt' && grep -q 'jarvis-models key deepseek' '$T/review-nokey.txt'"

# when it goes wrong
echo api-error > "$MFX/mode"; JM review deepseek --cwd "$RV" > "$T/review-fail.out" 2> "$T/review-fail.err"; r7=$?; rvcwd=$(mlast .cwd)
check "a review the provider fails says so, prints no review, is written down as failed, and its copy is gone all the same" "[ $r7 = 1 ] && [ ! -s '$T/review-fail.out' ] && grep -q 'deepseek: API Error: 401' '$T/review-fail.err' && [ \"\$(mulast '[.feature, (.ok | tostring)] | join(\" \")')\" = 'review:deepseek false' ] && [ -n '$rvcwd' ] && [ ! -e '$rvcwd' ]"
echo old-claude > "$MFX/mode"; JM review deepseek --cwd "$RV" > /dev/null 2> "$T/review-old.err"; r8=$?; rm -f "$MFX/mode"
check "...and a Claude Code too old to keep it inside the copy is not used another way: it says to update it" "[ $r8 = 1 ] && grep -q \"this Claude Code doesn't know --restricted\" '$T/review-old.err' && grep -q 'claude update' '$T/review-old.err'"

# a Claude model, by its name in your list
JM review fast --cwd "$RV" > "$T/review-fast.out" 2>/dev/null; rc=$?
check "a Claude model reviews the same way: the same copy, the same tools, on your own Claude" "[ $rc = 0 ] && [ \"\$(cat '$T/review-fast.out')\" = ok ] && [ \"\$(mmodel)\" = claude-haiku-5-5 ] && [ \"\$(mlast .base)\" = '' ] && [ \"\$(mlast .files)\" = '.gitignore|README.md|new.py|newer.py|src/cart.py|src/old.py|src/web.js|' ] && mlast '.args' | jq -e 'index(\"--restricted\") != null' >/dev/null && [ \"\$(mulast '[.feature, .engine] | join(\" \")')\" = 'review:fast claude' ]"
rm -f "$MFX/ls"; rm -rf "$MFX/seen"; JM disconnect deepseek >/dev/null 2>&1; aenv; tclear
