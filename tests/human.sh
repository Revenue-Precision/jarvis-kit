# shellcheck shell=bash
# tests/human.sh — sourced by tests/run.sh (uses its ok/bad/check, $KIT, $T). Drives jarvis-human ("For you") in a
# throwaway HOME with fake reports and a fake Hub (JARVIS_HUB_FAKE): nothing reaches the real Hub.
echo "== jarvis-human (For you: report steps, own steps, Hub tasks)"
HH=$T/home-human; FH=$T/fake-hub; mkdir -p "$HH/.config/jarvis" "$HH/.local/share/jarvis/jobs/1202-100000-shop" \
  "$HH/.local/share/jarvis/jobs/1202-110000-shop" "$HH/.local/share/jarvis/night" "$FH"
JH=$KIT/modules/core/home/.local/bin/jarvis-human
echo 'JARVIS_USER_NAME="Sam"' > "$HH/.config/jarvis/kit.env"
echo '{"id":"1202-100000-shop","task":"Shop: fix checkout","status":"done"}' > "$HH/.local/share/jarvis/jobs/1202-100000-shop/job.json"
cat > "$HH/.local/share/jarvis/jobs/1202-100000-shop/result.md" <<'MD'
# Checkout fixed

Opened https://github.com/example/shop/pull/45 and https://github.com/example/shop/pull/46.

## What changed
- The button no longer double-charges.

## For Sam and Robin
- **Robin**: add the cron line from PR #45 to the server.
- Sam: merge release PR #46 once it's green.
- Buy a USB-C adapter for the test phone.
  It needs to be USB 3.

## Decisions for you (also on the backlog)
1. Decide the Tailscale tag for the shop box.

## DB steps
- Run `alter table orders add column refunded boolean;` on the shop database.

## For Robin
- Rotate the deploy key.

## For Sam
Still open from before: the cron line.
MD
cat > "$HH/.local/share/jarvis/jobs/1202-110000-shop/result.md" <<'MD'
## For you
Approve the refund wording in the email template.
MD
cat > "$FH/rows.json" <<'JSON'
[{"id":"u1","code":"T26-7","title":"Sign the supplier contract","status":"in_progress","assigned_to":"sam@example.com","created_at":"2026-12-01T09:00:00Z"},
 {"id":"u2","code":"T26-8","title":"Robin's task","status":"sprint","assigned_to":"robin@example.com"},
 {"id":"u3","code":"T26-9","title":"Old one","status":"done","assigned_to":"sam@example.com"}]
JSON
H() { HOME=$HH JARVIS_HUB_FAKE=$FH/rows.json "$JH" "$@" 2>&1; }
out=$(H list --json)
check "who: the kit's name" "[ \"\$(H whoami)\" = Sam ]"
check "report steps for you: own items, decisions, DB steps, a section's paragraph" \
  "jq -e '[.items[] | select(.source==\"report\") | .text] | (index(\"merge release PR #46 once it'\\''s green.\") != null) and (index(\"Buy a USB-C adapter for the test phone. It needs to be USB 3.\") != null) and (index(\"Decide the Tailscale tag for the shop box.\") != null) and (index(\"Approve the refund wording in the email template.\") != null) and (any(.[]; startswith(\"Run alter table orders\")))' <<<\"\$out\" >/dev/null"
check "someone else's steps stay out (Robin: …, For Robin), and 'still open' repeats too" \
  "! grep -qE 'cron line|deploy key|Still open' <<<\"\$out\""
check "a step about PR #46 links that PR; the project comes from the job" \
  "jq -e '.items[] | select(.text | startswith(\"merge release\")) | .url == \"https://github.com/example/shop/pull/46\" and .project == \"Shop\" and (.uid | startswith(\"r:1202-100000-shop:\"))' <<<\"\$out\" >/dev/null"
check "DB steps are kind db, decisions kind decision" \
  "jq -e '([.items[] | select(.kind==\"db\")] | length) == 1 and ([.items[] | select(.kind==\"decision\")] | length) == 1' <<<\"\$out\" >/dev/null"
check "Hub: your open tasks only" \
  "jq -e '[.items[] | select(.source==\"hub\") | .uid] == [\"hub:T26-7\"] and .hub == \"ok\"' <<<\"\$out\" >/dev/null"
check "count = open steps" "[ \"\$(H count)\" = 6 ]"
uid=$(jq -r '.items[] | select(.text | startswith("Decide the Tailscale")) | .uid' <<<"$out")
H done "$uid" >/dev/null
touch "$HH/.local/share/jarvis/jobs/1202-100000-shop/result.md"
out2=$(H list --json)
check "done stays done after a rescan (stable ids, no re-adding)" \
  "jq -e '[.items[] | select(.text | startswith(\"Decide the Tailscale\"))] | length == 1 and .[0].done != \"\" and .[0].open == false' <<<\"\$out2\" >/dev/null"
check "a deleted step isn't added back" \
  "jq '.tasks |= map(select(.text | startswith(\"Buy a USB-C\") | not))' '$HH/.local/share/jarvis/tasks.json' > '$T/t.json' && mv '$T/t.json' '$HH/.local/share/jarvis/tasks.json' && ! H list | grep -q 'USB-C'"
jq '.tasks += [{"id": 900, "text": "An old one", "owner": "me", "done": true, "added": "2026-01-01 09:00"}]' "$HH/.local/share/jarvis/tasks.json" > "$T/t.json" && mv "$T/t.json" "$HH/.local/share/jarvis/tasks.json"
check "older lists (done: true) still read, and old done steps stay out" "H list --json | jq -e '[.items[] | select(.text==\"An old one\")] | length == 0' >/dev/null"
H add "Book the dentist" >/dev/null
own=$(H list --json | jq -r '.items[] | select(.text=="Book the dentist") | .uid')
check "add: your own step, id t:<n>, shared with jtask" "[[ '$own' == t:* ]] && jq -e '.tasks[] | select(.text==\"Book the dentist\" and .owner==\"me\")' '$HH/.local/share/jarvis/tasks.json' >/dev/null"
H snooze "$own" 3 >/dev/null
check "snooze hides it from the count until then" \
  "H list --json | jq -e --arg u '$own' '.items[] | select(.uid==\$u) | .open == false and .snooze > \"\"' >/dev/null && [ \"\$(H count)\" = 4 ]"
H unsnooze "$own" >/dev/null
check "unsnooze brings it back" "[ \"\$(H count)\" = 5 ]"
H done hub:T26-7 >/dev/null
check "Hub done: moved to Done on the Hub, as the assignee" \
  "jq -e 'select(.tool==\"move_task\") | .taskId==\"T26-7\" and .status==\"done\" and .actor==\"sam@example.com\"' '$FH/rows.json.log' >/dev/null"
check "and it shows as done here before the Hub is read again" \
  "H list --json | jq -e '.items[] | select(.uid==\"hub:T26-7\") | .done != \"\"' >/dev/null"
check "unknown ids are refused" "! HOME=$HH JARVIS_HUB_FAKE=$FH/rows.json '$JH' done r:nope >/dev/null 2>&1"
check "no Hub configured: the list still works and says so" \
  "HOME=$HH '$JH' list --json | jq -e '.hub == \"off\"' >/dev/null"

# agent-loop cards: shown by what they need from you; done never moves them to Done
cat > "$FH/loop.json" <<'JSON'
[{"id":"l1","code":"T26-20","title":"Rewrite the pricing call to action","status":"sprint","stage":"Approved","blocked":true,"assigned_to":"sam@example.com",
  "qa":{"human":[{"id":"a1","kind":"decision","text":"Which call to action: Ver plano or Comprar?","for":"Sam"}]}},
 {"id":"l2","code":"T26-21","title":"Fix the cart total","status":"review","stage":"PR review","blocked":false,"assigned_to":"sam@example.com",
  "pr_url":"https://github.com/example/shop/pull/7","qa":{"review":{"summary":"Fixes the total."},"human":[{"id":"d1","kind":"db","text":"DB step: apply 0042_cta.sql after it merges","for":"Sam"}]}},
 {"id":"l3","code":"T26-22","title":"Being built","status":"in_progress","stage":"Building","blocked":false,"assigned_to":"sam@example.com"}]
JSON
L() { HOME=$HH JARVIS_HUB_FAKE=$FH/loop.json "$JH" "$@" 2>&1; }
lo=$(L list --json --refresh)
check "loop cards: Unblock (with the agent's question) and Review and merge (with the PR); cards being built don't show" \
  "jq -e '([.items[] | select(.uid==\"hub:T26-20\") | select(.kind==\"unblock\" and (.text|startswith(\"Unblock T26-20\")) and (.detail|contains(\"Ver plano\")))] | length==1) and ([.items[] | select(.uid==\"hub:T26-21\") | select(.kind==\"review\" and .url==\"https://github.com/example/shop/pull/7\")] | length==1) and ([.items[] | select(.uid==\"hub:T26-22\")] | length==0)' <<<\"\$lo\" >/dev/null"
check "loop steps for you are copied into your list once (they stay after the card is done)" \
  "jq -e '[.items[] | select(.uid==\"hub:T26-21:d1\" and .kind==\"db\")] | length==1' <<<\"\$lo\" >/dev/null && [ \"\$(jq '[.tasks[] | select(.uid==\"hub:T26-21:d1\")] | length' '$HH/.local/share/jarvis/tasks.json')\" = 1 ] && L list --json >/dev/null && [ \"\$(jq '[.tasks[] | select(.uid==\"hub:T26-21:d1\")] | length' '$HH/.local/share/jarvis/tasks.json')\" = 1 ]"
L done hub:T26-20 "Go with Ver plano" >/dev/null
check "done on a blocked loop card unblocks it on the Hub with your answer (no move to Done)" \
  "jq -e 'select(.tool==\"update_task\" and .taskId==\"T26-20\") | .blocked==false and (.qa|fromjson|.answers[0].text)==\"Go with Ver plano\"' '$FH/loop.json.log' >/dev/null && ! jq -e 'select(.tool==\"move_task\")' '$FH/loop.json.log' >/dev/null"
L done hub:T26-21 >/dev/null
check "done on a PR-review loop card stays local (merging moves it)" \
  "! jq -e 'select(.tool==\"move_task\")' '$FH/loop.json.log' >/dev/null && L list --json | jq -e '.items[] | select(.uid==\"hub:T26-21\") | .done != \"\"' >/dev/null"
L done hub:T26-22 >/dev/null
check "done on a loop card being built never moves it (the old fall-through to Done)" \
  "! jq -e 'select(.tool==\"move_task\")' '$FH/loop.json.log' >/dev/null"
# qa as a JSON string, a hold just answered (unblocked, not rebuilt yet), and a decision on a PR card: none of
# these questions become loose steps; a new question on the same card brings the Unblock item back
cat > "$FH/loop2.json" <<'JSON'
[{"id":"m1","code":"T26-30","title":"Answered, not rebuilt","status":"sprint","stage":"Approved","blocked":false,"assigned_to":"sam@example.com",
  "qa":"{\"waiting_since\":\"2026-12-02 10:00\",\"human\":[{\"id\":\"q1\",\"kind\":\"step\",\"text\":\"Pick a colour for the header\",\"for\":\"Sam\"}]}"},
 {"id":"m2","code":"T26-31","title":"A PR with a note","status":"review","stage":"PR review","blocked":false,"assigned_to":"sam@example.com",
  "pr_url":"https://github.com/example/shop/pull/8","qa":"{\"sha\":\"s1\",\"human\":[{\"id\":\"q2\",\"kind\":\"decision\",\"text\":\"Keep the old URL?\",\"for\":\"Sam\"},{\"id\":\"q3\",\"kind\":\"step\",\"text\":\"Set the env var FOO on Vercel\",\"for\":\"Sam\"}]}"}]
JSON
L2() { HOME=$HH JARVIS_HUB_FAKE=$FH/loop2.json "$JH" "$@" 2>&1; }
lo2=$(L2 list --json --refresh)
check "loop steps: qa as a JSON string is read; a hold's question and a decision never become loose steps" \
  "jq -e '([.items[] | select(.uid==\"hub:T26-31:q3\")] | length==1) and ([.items[] | select(.uid==\"hub:T26-30:q1\" or .uid==\"hub:T26-31:q2\")] | length==0) and ([.items[] | select(.uid==\"hub:T26-31\" and .loop.stage==\"PR review\")] | length==1)' <<<\"\$lo2\" >/dev/null"
L2 done hub:T26-31 >/dev/null
python3 - "$FH/loop2.json" <<'PY'
import json, sys; rows = json.load(open(sys.argv[1])); rows[1]["qa"] = json.dumps(dict(json.loads(rows[1]["qa"]), sha="s2")); json.dump(rows, open(sys.argv[1], "w"))
PY
check "a new review round on the same PR brings Review and merge back" \
  "L2 list --json --refresh | jq -e '.items[] | select(.uid==\"hub:T26-31\") | .open' >/dev/null"
printf '## DB steps\n- Run the backfill:\n```sh\n# back up first\npg_dump x\n```\n- Then check the counts\n' > "$HH/fence.md"
check "a code block's # comment doesn't end a DB steps section" \
  "HOME=$HH python3 -c 'import importlib.machinery as m, importlib.util as u, sys; l=m.SourceFileLoader(\"jh\", sys.argv[1]); mod=u.module_from_spec(u.spec_from_loader(\"jh\", l)); l.exec_module(mod); s=[t for _k, t, _u, _h in mod.steps_in(open(sys.argv[2]).read(), \"Sam\")]; sys.exit(not (len(s)==2 and s[1].startswith(\"Then check\")))' '$JH' '$HH/fence.md'"
# answering a step an agent left in its report: ticked off, kept with the step, and left for that agent's next job
echo '{"id":"1202-110000-shop","task":"Shop: refunds","source":"shop","status":"done"}' > "$HH/.local/share/jarvis/jobs/1202-110000-shop/job.json"
ask=$(H list --json | jq -r '.items[] | select(.text | startswith("Approve the refund")) | .uid')
H done "$ask" "Yes,  use the
short wording" >/dev/null
check "an answer to a report step: done, kept with the step, and written for that agent (one line)" \
  "H list --json | jq -e --arg u '$ask' '.items[] | select(.uid==\$u) | .done != \"\" and .answer == \"Yes, use the short wording\"' >/dev/null && [ \"\$(wc -l < '$HH/.local/share/jarvis/answers/shop.md')\" -eq 1 ] && grep -q 'asked: Approve the refund wording in the email template. Answer: Yes, use the short wording' '$HH/.local/share/jarvis/answers/shop.md'"
check "asks: a decision or a question opens the answer box, a chore doesn't; your own steps take no answer" \
  "H list --json | jq -e '([.items[] | select(.text | startswith(\"Decide the Tailscale\")) | .asks] == [true]) and ([.items[] | select(.text | startswith(\"merge release\")) | .asks] == [false])' >/dev/null && H done '$own' 'a note' >/dev/null && ! ls '$HH/.local/share/jarvis/answers' | grep -qv '^shop.md$' && H list --json | jq -e --arg u '$own' '.items[] | select(.uid==\$u) | .answer == \"\"' >/dev/null"
# junk and split steps: "None.", tool output, a paragraph after the list, bare list entries kept with their step
cat > "$HH/junk.md" <<'MD'
## For Sam
- Apply the migrations below, before creating the accounts:
- PT shop: `supabase/migrations/0032_admin.sql`
- FR shop: `supabase/fr/migrations/0012_admin.sql`
- Approve the privacy wording
  in all five languages.
  - The French one first.

The full steps are in docs/admin.md.

## Decisions (for Sam)
- None.

## DB steps
- **Portugal:** run `supabase/migrations/0030_email.sql`.
- **France:** run `supabase/fr/migrations/0010_email.sql`.
- Each adds one column, additive only.

WARNING: co_restore: couldn't restore the stash "jarvis-shop-1" in /tmp/shop; it is still in git stash list

## Manual steps
- N/A
- Nothing for you.
MD
cat > "$HH/junk.py" <<'PY'
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("jh", sys.argv[1]); mod = u.module_from_spec(u.spec_from_loader("jh", l)); l.exec_module(mod)
s = [(k, t) for k, t, _u, _h in mod.steps_in(open(sys.argv[2]).read(), "Sam")]
want = [("step", "Apply the migrations below, before creating the accounts: PT shop: supabase/migrations/0032_admin.sql; FR shop: supabase/fr/migrations/0012_admin.sql"),
        ("step", "Approve the privacy wording in all five languages. The French one first."),
        ("db", "Portugal: run supabase/migrations/0030_email.sql; France: run supabase/fr/migrations/0010_email.sql."),
        ("db", "Each adds one column, additive only.")]
assert s == want, "\n".join(map(repr, s))
PY
check "parser: drops None./N/A/Nothing, log lines (WARNING: …) and a trailing paragraph; keeps sub-bullets and list entries with their step" \
  "HOME=$HH python3 '$HH/junk.py' '$JH' '$HH/junk.md'"
