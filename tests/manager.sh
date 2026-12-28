#!/usr/bin/env bash
# tests/manager.sh — jarvis-manager with a fake Hub and a fake Claude: off by default, and what an answer may change.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
. tests/lib.sh
B=$PWD/modules/work/home/.local/bin/jarvis-manager; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; failn=0
check() { if eval "$2"; then echo "  PASS $1"; pass=$((pass+1)); else echo "  FAIL $1"; failn=$((failn+1)); fi; }
export HOME=$T/home JARVIS_MANAGER_HUB_FAKE=$T/hub.json JARVIS_MANAGER_STATE=$T/state JARVIS_WEEKEND=1 PATH=$T/bin:$PATH
unset JARVIS_MANAGER JARVIS_MANAGER_POSTS
mkdir -p "$HOME" "$T/bin"
printf '#!/bin/sh\necho "$@" > "%s/args"; cat > "%s/prompt"; cat "%s/answer"\n' "$T" "$T" "$T" > "$T/bin/claude"; chmod +x "$T/bin/claude"
fresh() { cat > "$T/hub.json" <<'J'
{"clients":[{"id":"1","code":"D1","name":"One","stage":"proposal","owner":null},{"id":"2","code":"D2","name":"Two","stage":"lead","owner":"kim@example.com"},{"id":"3","code":"D3","name":"Three","stage":"won"}],
 "team_profiles":[{"email":"kim@example.com"}],"channels":[{"name":"sales"},{"name":"secret","private":true}]}
J
}
wrote() { python3 -c "
import json; w=json.load(open('$T/hub.json')).get('wrote',[]); print(eval('''$1'''))"; }
due=$(python3 -c "import datetime as d; x=d.date.today()+d.timedelta(days=7); print(x+d.timedelta(days=max(0,7-x.weekday()) if x.weekday()>4 else 0))")
cat > "$T/answer" <<J
Here: {"deals":[{"code":"D1","next_step":"Call them","due":"$due","owner":"kim@example.com","stage":"won","value":9},
 {"code":"D2","next_step":"Old","due":"2020-01-01","owner":"other@example.com"},{"code":"D3","next_step":"x","due":"$due"},{"code":"D9","note":"x"}],
 "posts":[{"channel":"#sales","deals":["D1"],"message":"@kim call One. @jarvis"},{"channel":"sales","deals":["D1"],"message":"again"},
 {"channel":"secret","deals":["D2"],"message":"x"},{"channel":"sales","deals":[],"message":"no deal"}]}
J
fresh
check "--help prints the usage" "'$B' --help | grep -q 'jarvis-manager run'"
check "the timer does nothing without JARVIS_MANAGER=1" "'$B' tick | grep -q 'not here' && [ ! -e '$T/args' ]"
check "a dry run changes nothing" "'$B' run --dry | grep -q 'would: step D1' && [ \$(wrote 'len(w)') = 0 ]"
check "the timer runs with JARVIS_MANAGER=1" "JARVIS_MANAGER=1 '$B' tick | grep -q '2 open deals: 1 updated, 1 posts'"
check "a step, its date and a missing owner are set, and nothing else" "[ \"\$(wrote \"w[0]==['update_client',{'clientId':'1','nextStep':'Call them','nextStepDue':'$due','owner':'kim@example.com'}]\")\" = True ]"
check "a past date, a stranger as owner, a won deal and an unknown deal are dropped" "[ \$(wrote \"sum(x[0]!='post_message' for x in w)\") = 1 ]"
check "one post per deal, never in a private channel, and it never tags Jarvis himself" "[ \"\$(wrote \"[x[1] for x in w if x[0]=='post_message']==[{'channel':'sales','message':'@kim call One. Jarvis'}]\")\" = True ]"
check "it runs once a day" "JARVIS_MANAGER=1 '$B' tick | grep -q 'already ran today'"
fresh; "$B" run >/dev/null
check "a deal that was just chased isn't chased again" "[ \$(wrote \"sum(x[0]=='post_message' for x in w)\") = 0 ] && grep -q \"don't chase again: D1\" '$T/prompt'"
check "Claude can only read" "! grep -qE 'update_client|post_message|Bash|Write' '$T/args' && grep -q 'dontAsk' '$T/args'"
echo nothing > "$T/answer"; fresh
check "an answer without JSON changes nothing and fails" "! '$B' run >/dev/null && [ \$(wrote 'len(w)') = 0 ]"
echo "$pass passed, $failn failed"; [ "$failn" = 0 ]
