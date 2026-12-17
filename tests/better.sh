#!/usr/bin/env bash
# tests/better.sh — jarvis-better (docs/sops/one-percent-better.md) with a fake Hub and a fake Claude: the host guard,
# the rule that "better" needs proof, a person's answer, the order (stuck first), and what the evening may not change.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
KIT=$PWD; B=$KIT/modules/work/home/.local/bin/jarvis-better; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { if eval "$2"; then echo "  PASS $1"; pass=$((pass+1)); else echo "  FAIL $1"; failn=$((failn+1)); fi; }
export HOME=$T/home JARVIS_BETTER_HUB_FAKE=$T/hub.json JARVIS_BETTER_CONF=$T/conf.json JARVIS_BETTER_STATE=$T/state JARVIS_WEEKEND=1 PATH=$T/bin:$PATH
unset JARVIS_BETTER_HOST
mkdir -p "$HOME" "$T/bin"
echo '{"projects":[{"key":"one","title":"One"},{"key":"two","title":"Two"},{"key":"BAD KEY","title":"x"}]}' > "$T/conf.json"
printf '#!/bin/sh\necho "$@" >> "%s/args"; cat > "%s/prompt"; cat "%s/answer"\n' "$T" "$T" "$T" > "$T/bin/claude"; chmod +x "$T/bin/claude"
day() { "$B" show --json | python3 -c "
import sys,json
p=next(p for p in json.load(sys.stdin)['projects'] if p['key']=='$1'); d=next((d for d in p['days'] if d['date']=='$2'),{}); print(eval('''$3'''))"; }
today=$(date +%F)

check "--help prints the usage" "'$B' --help | grep -q '1% better'"
check "a tick does nothing without JARVIS_BETTER_HOST=1" "'$B' tick morning | grep -q 'not here' && [ ! -e '$T/args' ]"
cat > "$T/days.json" <<'J'
{"one":{"days":[{"date":"2026-01-05","status":"better","aim":"a","checks":[{"text":"c","ok":true}],"proof":"merged"},
 {"date":"2026-01-06","status":"better","aim":"b","checks":[{"text":"c","ok":true}],"proof":"Kim said so","proof_from":"person"}]},
 "two":{"days":[{"date":"2026-01-05","status":"none","reason":"r"},{"date":"2026-01-06","status":"none","reason":"r"}]}}
J
"$B" import "$T/days.json" 2>/dev/null
check "better without proof from a person or a number is stored as shipped" "[ \$(day one 2026-01-05 \"d['status']\") = shipped ]"
check "better with proof stays better" "[ \$(day one 2026-01-06 \"d['status']\") = better ]"
check "the project without progress comes first" "'$B' show | head -1 | grep -q '^Two.*no progress for 2 days'"
check "importing twice makes no second card and keeps the days" "'$B' import '$T/days.json' 2>/dev/null; [ \$(python3 -c \"import json;print(len(json.load(open('$T/hub.json'))))\") = 2 ]"
"$B" confirm one 2026-01-05 "Kim used it"
check "a person's yes makes it better" "[ \"\$(day one 2026-01-05 \"d['status']+d['proof']\")\" = 'betterKim used it' ]"
"$B" notfixed one 2026-01-06 "still slow"
check "a person's no takes it back, with the note" "[ \"\$(day one 2026-01-06 \"d['status']+d['reason']\")\" = 'noneNot fixed yet: still slow' ]"
check "confirming a day that isn't there fails" "! '$B' confirm one 2020-01-01 2>/dev/null"

echo 'Here: {"direction":"There","aim":"It works","why":"w","checks":["c1","c2"],"card":"nonsense"}' > "$T/answer"
"$B" morning one 2>/dev/null
check "the morning sets an open aim with its checks" "[ \"\$(day one $today \"d['status']+str(len(d['checks']))+str('card' in d)\")\" = open2False ]"
check "the Claude run can't write anywhere" "! grep -qE 'Write|Edit|create_task|update_task|post_message|dangerously' '$T/args'"
check "this machine's own settings and other MCP servers stay out of the run" "grep -q -- '--setting-sources  --strict-mcp-config' '$T/args' && grep -q -- '--permission-mode dontAsk' '$T/args' && ! ls '$T/state' | grep -q mcp-"
check "the morning sees what wasn't fixed" "grep -q 'still slow' '$T/prompt'"
"$B" morning one 2>/dev/null
check "a second morning run asks nothing" "[ \$(wc -l < '$T/args') = 1 ]"
echo '{"days":[{"date":"'$today'","status":"better","checks":[{"text":"c1","ok":true},{"text":"invented","ok":true}],"proof":"p","proof_from":"number"},{"date":"2026-01-05","status":"none","reason":"x"}]}' > "$T/answer"
"$B" evening one 2>/dev/null
check "one check left open: not better, and checks can't be added" "[ \"\$(day one $today \"d['status']+str(len(d['checks']))\")\" = shipped2 ]"
check "the evening never overrides a person's answer" "[ \$(day one 2026-01-05 \"d['status']\") = better ]"
"$B" note one $today "the button is hard to find"; "$B" number one 12 2026-01-05; "$B" number one 15 2026-01-06; "$B" owner one Kim
check "a note is kept with who and when, and judges nothing" "[ \"\$(day one $today \"d['status']+d['notes'][0]['text']\")\" = 'shippedthe button is hard to find' ]"
check "an empty note, and a number in words, are refused" "! '$B' note one $today ' ' 2>/dev/null && ! '$B' number one lots 2>/dev/null"
check "the owner and the number from first to last are shown" "'$B' show --json | python3 -c \"import sys,json;p=next(p for p in json.load(sys.stdin)['projects'] if p['key']=='one');assert p['owner']=='Kim' and p['number']['first']==12 and p['number']['last']==15\""
echo '{"days":[{"date":"'$today'","status":"shipped","checks":[],"area":"sales","revenue":"Buyers can pay","number":99}]}' > "$T/answer"
"$B" evening one 2>/dev/null
check "the evening fills area and number, and keeps the note" "[ \"\$(day one $today \"d['area']+str(d['number'])+str(len(d['notes']))\")\" = sales991 ]"
echo '{"days":[{"date":"'$today'","status":"shipped","area":"cost","number":5}]}' > "$T/answer"
"$B" evening one 2>/dev/null
check "a second evening never changes the area or the number" "[ \"\$(day one $today \"d['area']+str(d['number'])\")\" = sales99 ]"
"$B" goal one money
check "a main goal is kept with the owner, and reaches the morning's question" "'$B' show --json | python3 -c \"import sys,json;p=next(p for p in json.load(sys.stdin)['projects'] if p['key']=='one');assert p['owner']=='Kim' and p['main_goal']=='money'\" && '$B' morning one --dry | grep -q 'above everything else: make money'"
check "an unknown goal is refused" "! '$B' goal one fame 2>/dev/null"
echo '{"people":[{"name":"Kim","github":"KimK"}],"projects":[{"key":"one","title":"One","repo":"acme/one","main_goal":"cost"},{"key":"two","title":"Two","main_goal":"cost"}]}' > "$T/conf.json"
printf '#!/bin/sh\necho x >> "%s/gh"; printf "kimk\\tKim K\\n\\tStranger\\nkimk\\tKim K\\n"\n' "$T" > "$T/bin/gh"; chmod +x "$T/bin/gh"
check "pushes are counted by person, under the team's names" "'$B' show --json | python3 -c \"import sys,json;v=json.load(sys.stdin);p=next(p for p in v['projects'] if p['key']=='one');assert v['people']==['Kim'] and p['pushes']==[{'name':'Kim','count':2},{'name':'Stranger','count':1}]\""
"$B" show --json > /dev/null
check "GitHub is asked once an hour, not every time" "[ \$(wc -l < '$T/gh') = 1 ]"
check "the file's goal counts until a person chooses; choosing none sticks" "'$B' goal two '' && '$B' show --json | python3 -c \"import sys,json;g={p['key']:p['main_goal'] for p in json.load(sys.stdin)['projects']};assert g=={'one':'money','two':''}\""
python3 - "$T/conf.json" <<'P'
import json,sys
c=json.load(open(sys.argv[1])); c["projects"]+=[{"key":k,"title":k,"repo":"acme/"+k} for k in ("three","four","five")]; json.dump(c,open(sys.argv[1],"w"))
P
aimcard() { python3 -c "import json;r=[x for x in json.load(open('$T/hub.json')) if str(x.get('source_key')).startswith('aim:$1:')];print(len(r), *([r[0]['stage'],r[0]['product'],r[0]['assignee']] if r else []))"; }
echo '{"aim":"A buyer can pay on a phone","checks":["The pay button shows at 390 px"],"build":"Move the pay button above the fold on the pricing page, and change nothing else there."}' > "$T/answer"
"$B" morning three 2>/dev/null
check "an aim makes no card for the build loop unless that is switched on" "[ \"\$(aimcard three)\" = 0 ]"
JARVIS_BETTER_BUILD=1 "$B" morning four 2>/dev/null
check "switched on, an aim an agent can do becomes one Approved card for Jarvis" "[ \"\$(aimcard four)\" = '1 Approved four Jarvis' ]"
echo '{"aim":"Ask the client whether it helped","checks":["They answered"],"build":""}' > "$T/answer"
JARVIS_BETTER_BUILD=1 "$B" morning five 2>/dev/null
check "an aim that needs a person makes no card, and is still set" "[ \"\$(aimcard five)\" = 0 ] && [ \"\$(day five $today \"d['status']\")\" = open ]"
echo 'sorry' > "$T/answer"
check "an answer that isn't a record fails and changes nothing" "! '$B' evening two 2>/dev/null && [ \"\$(day two $today d)\" = '{}' ]"
python3 - "$T/hub.json" <<'P'
import json,sys
r=json.load(open(sys.argv[1])); r[0]["readouts"]="{broken"; json.dump(r,open(sys.argv[1],"w"))
P
check "a record that can't be read is never overwritten" "! '$B' confirm one 2026-01-05 2>/dev/null && grep -q '{broken' '$T/hub.json'"
check "the last copy is shown when the Hub can't be read" "'$B' show --json 2>/dev/null | grep -q 'out of date' && '$B' show 2>/dev/null | grep -q '^One'"
check "the team's list is valid and every project has a goal" "python3 -c \"import json;p=json.load(open('$KIT/profiles/server/home/.config/jarvis/better.json'))['projects'];assert p and all(x['goal'] and x['repo'] for x in p)\""
echo "better: $pass passed, $failn failed"
[ $failn = 0 ]
