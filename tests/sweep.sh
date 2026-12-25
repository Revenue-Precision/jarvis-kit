# shellcheck shell=bash
# tests/sweep.sh — sourced by tests/run.sh (uses its ok/bad/check, $KIT, $T). Drives jarvis-sweep in a throwaway HOME
# with a fake journal, a fake For you list, a fake Claude Code chat and a fake Claude run: nothing real is read or
# changed, and kit pull requests are off (JARVIS_SWEEP_KIT_PR=0), so the kit's own clone is never touched.
echo "== jarvis-sweep (friction found, small fixes, the guess at today, did the fixes hold)"
HS=$T/home-sweep; FS=$T/fake-sweep; SW=$KIT/modules/core/home/.local/bin/jarvis-sweep
mkdir -p "$HS/.config/jarvis" "$HS/.local/bin" "$HS/Work/briefs" "$HS/.claude/projects/-home-x-Work" "$FS"
printf 'JARVIS_USER_NAME="Sam"\nJARVIS_WORK_DIR="%s/Work"\nJARVIS_SWEEP_KIT_PR="0"\n' "$HS" > "$HS/.config/jarvis/kit.env"
NOWS=$(date +%s); DAYS=$(date +%F)
# The journal: A fails twice; B fails right after a boot, its script missing; C runs 12 times printing the same thing
python3 - "$FS/journal.jsonl" "$FS/boots.json" "$NOWS" "$HS" <<'PYEOF'
import json, sys
out, boots, now, home = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
us = lambda t: str(int(t * 1e6))
E = []
def sysd(unit, msg, t, boot="b1"):
    E.append({"USER_UNIT": unit, "SYSLOG_IDENTIFIER": "systemd", "MESSAGE": msg, "__REALTIME_TIMESTAMP": us(t), "_BOOT_ID": boot})
def proc(unit, msg, t, boot="b1"):
    E.append({"_SYSTEMD_USER_UNIT": unit, "SYSLOG_IDENTIFIER": unit[:-8], "MESSAGE": msg, "__REALTIME_TIMESTAMP": us(t), "_BOOT_ID": boot})
for k, t in enumerate((now - 7200, now - 3600)):
    sysd("jarvis-a.service", "Starting A...", t); proc("jarvis-a.service", "error: the Hub said 500", t + 1)
    sysd("jarvis-a.service", "jarvis-a.service: Failed with result 'exit-code'.", t + 2)
    sysd("jarvis-a.service", "jarvis-a.service: Consumed 1.2s CPU time.", t + 2)
boot = now - 5000
sysd("jarvis-b.service", "Starting B...", boot + 30, "b2")
sysd("jarvis-b.service", f"jarvis-b.service: Failed at step EXEC spawning {home}/Work/tool/run.sh: No such file or directory", boot + 31, "b2")
sysd("jarvis-b.service", "jarvis-b.service: Failed with result 'exit-code'.", boot + 31, "b2")
for k in range(12):
    t = now - 80000 + k * 6000
    sysd("jarvis-c.service", "Starting C...", t); proc("jarvis-c.service", f"PR #7: running the tests again ({k} of 12, 41 passed)", t + 5)
    sysd("jarvis-c.service", "jarvis-c.service: Consumed 45.5s CPU time.", t + 70)
sysd("jarvis-e.service", "Starting E...", now - 600)   # E is stopped by hand (SIGTERM): not a failure
sysd("jarvis-e.service", "jarvis-e.service: Main process exited, code=killed, status=15/TERM", now - 580)
sysd("jarvis-e.service", "jarvis-e.service: Failed with result 'signal'.", now - 580)
sysd("jarvis-e.service", "jarvis-e.service: Consumed 5.2s CPU time.", now - 580)
sysd("jarvis-sun.service", "Starting S...", now - 7200); proc("jarvis-sun.service", "weekend: shop not run (JARVIS_WEEKEND=1 to run anyway)", now - 7199)   # S only ever declines to run
sysd("jarvis-sun.service", "jarvis-sun.service: Consumed 20ms CPU time.", now - 7198)
sysd("jarvis-quiet.service", "Starting Q...", now - 100); sysd("jarvis-quiet.service", "jarvis-quiet.service: Consumed 15ms CPU time.", now - 99)
open(out, "w").write("\n".join(json.dumps(e) for e in E) + "\n")
json.dump([{"index": -1, "boot_id": "b1", "first_entry": int(us(now - 900000)), "last_entry": int(us(now - 5100))},
           {"index": 0, "boot_id": "b2", "first_entry": int(us(boot)), "last_entry": int(us(now))}], open(boots, "w"))
PYEOF
mkdir -p "$FS/bin"
cat > "$FS/bin/journalctl" <<EOF
#!/bin/sh
case "\$*" in *--list-boots*) cat "$FS/boots.json" ;; *) cat "$FS/journal.jsonl" ;; esac
EOF
cat > "$FS/bin/systemctl" <<EOF
#!/bin/sh
echo "\$*" >> "$FS/systemctl.log"
case "\$*" in *--failed*) echo "jarvis-d.service loaded failed failed Jarvis D" ;; esac
EOF
# For you: two copies of one step, and 26 open steps in all
python3 - "$FS/foryou.json" <<'PYEOF'
import json, sys
items = [{"uid": f"t:{n}", "text": f"Water plant number {n} in the hallway by the window", "added": "2026-12-01 09:00", "open": True}
         for n in range(24)]
items += [{"uid": "r:x:1", "text": "Restart the shop server after the crash on Tuesday", "added": "2026-12-19 09:00", "open": True, "report": "r1"},
          {"uid": "r:y:2", "text": "Restart the shop server after the crash on Tuesday.", "added": "2026-12-19 10:00", "open": True, "report": "r2"}]
json.dump({"me": "Sam", "items": items}, open(sys.argv[1], "w"))
PYEOF
printf '#!/bin/sh\ncat "%s/foryou.json"\n' "$FS" > "$HS/.local/bin/jarvis-human"
printf '#!/bin/sh\necho "$*" >> "%s/tell.log"\n' "$FS" > "$HS/.local/bin/jarvis-tell"
# The fake Claude run: keeps its arguments and prompt, answers with a note and a JSON object
cat > "$HS/.local/bin/jarvis-claude" <<EOF
#!/bin/sh
printf '%s\n' "\$@" > "$FS/claude-args.txt"; cat > "$FS/claude-prompt.txt"
echo 'Looked at everything. {"not": "this one"}'
echo '{"fixed": [{"key": "unit-repeat:jarvis-c.service", "what": "jarvis-c no longer runs the tests again when nothing changed", "pr": "https://github.com/example/kit/pull/9", "merged": true}],'
echo ' "today": ["Finish the checkout PR #12 on the shop: its review came back at 18:40."], "try": "Bind SUPER+ALT+J to the Jarvis session: you hunted for it 34 times yesterday.",'
echo ' "friction": [{"key": "unit-failing:jarvis-a.service", "line": "jarvis-a keeps failing on a Hub 500: watching"}]}'
EOF
chmod +x "$FS/bin/"* "$HS/.local/bin/"*
# A day of Claude Code: two corrections, one plain message, and lines that aren't typed by a person
TS=$(date -u -d '-2 hours' +%FT%T.000Z); OLD=$(date -u -d '-3 days' +%FT%T.000Z)
{ echo "{\"type\":\"user\",\"timestamp\":\"$OLD\",\"entrypoint\":\"cli\",\"cwd\":\"/x/Work/shop\",\"message\":{\"content\":\"why is this old one here again\"}}"
  echo "{\"type\":\"user\",\"timestamp\":\"$TS\",\"entrypoint\":\"cli\",\"cwd\":\"/x/Work/shop\",\"message\":{\"content\":\"why is the checkout still broken again\"}}"
  echo "{\"type\":\"user\",\"timestamp\":\"$TS\",\"entrypoint\":\"cli\",\"cwd\":\"/x/Work/shop\",\"isMeta\":true,\"message\":{\"content\":\"why is a meta line here\"}}"
  echo "{\"type\":\"user\",\"timestamp\":\"$TS\",\"entrypoint\":\"cli\",\"cwd\":\"/x/Work/shop\",\"message\":{\"content\":\"<system-reminder>stop</system-reminder>\"}}"
  echo "{\"type\":\"user\",\"timestamp\":\"$TS\",\"entrypoint\":\"cli\",\"cwd\":\"/x/Work/shop\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"dont merge it yet, I said wait\"}]}}"
  echo "{\"type\":\"user\",\"timestamp\":\"$TS\",\"entrypoint\":\"cli\",\"cwd\":\"/x/Work/blog\",\"message\":{\"content\":\"write the post about the launch\"}}"
} > "$HS/.claude/projects/-home-x-Work/s1.jsonl"
# A repo in the work folder whose checkout a job keeps switching (12 times today)
git init -q -b main "$HS/Work/shop" && git -C "$HS/Work/shop" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
for i in 1 2 3 4 5 6; do git -C "$HS/Work/shop" switch -q -c "b$i" 2>/dev/null; git -C "$HS/Work/shop" switch -q main; done
SWR() { HOME=$HS PATH="$FS/bin:$PATH" JARVIS_SWEEP_STATE="$HS/state" timeout 60 python3 -I "$SW" "$@"; }

SWR signals --json > "$FS/signals.json" 2>"$FS/signals.err"
keys=$(jq -r '.found[].key' "$FS/signals.json" 2>/dev/null | sort | paste -sd' ')
check "signals: a job failing again and again, one failing right after a boot, one repeating the same work, one failed now" "grep -q 'unit-failing:jarvis-a.service' <<<'$keys' && grep -q 'unit-boot-race:jarvis-b.service' <<<'$keys' && grep -q 'unit-repeat:jarvis-c.service' <<<'$keys' && grep -q 'unit-failing:jarvis-d.service' <<<'$keys'"
check "signals: a job that starts but only ever prints 'not run' (a weekend job under weekends-off) never runs" "grep -q 'unit-never-runs:jarvis-sun.service' <<<'$keys' && ! grep -q 'unit-never-runs:jarvis-quiet' <<<'$keys' && ! grep -q 'unit-never-runs:jarvis-c' <<<'$keys'"
check "...a quiet job that prints nothing is not 'repeating work', and C's 9 min of CPU stays under the CPU alarm" "! grep -q 'jarvis-quiet' <<<'$keys' && ! grep -q 'unit-cpu:jarvis-c' <<<'$keys' && jq -e '.units[] | select(.unit == \"jarvis-c.service\") | .runs24 == 12 and .cpu24_s == 546' '$FS/signals.json' >/dev/null"
check "...a job stopped on purpose (SIGTERM) is not counted as failing" "! grep -q 'jarvis-e' <<<'$keys' && jq -e '.units[] | select(.unit == \"jarvis-e.service\") | .fails48 == 0' '$FS/signals.json' >/dev/null"
check "...the boot failure is explained by its own run's line (the missing script)" "jq -e '.found[] | select(.key == \"unit-boot-race:jarvis-b.service\") | .why | test(\"Work/tool/run.sh: No such file\")' '$FS/signals.json' >/dev/null"
check "signals: a checkout switched under the person 12 times today (and nothing claimed about the installed scripts in a fresh HOME)" "grep -q 'checkout-churn:shop' <<<'$keys' && ! grep -q 'kit-drift' <<<'$keys'"
check "signals: For you copies and a pile of steps" "grep -q 'foryou-dup:' <<<'$keys' && grep -q 'foryou-pile' <<<'$keys'"
check "signals: only what the person typed in the last day (not meta lines, reminders or older messages), corrections picked out" "jq -e '.chats.messages == 3 and (.chats.corrections | length) == 2 and (.chats.corrections[0].where == \"shop\") and .chats.by_folder.blog == 1' '$FS/signals.json' >/dev/null"

SWR run --dry > "$FS/dry.out" 2>&1
check "run --dry prints what it found and writes nothing" "grep -q 'unit-failing:jarvis-a.service' '$FS/dry.out' && [ ! -e '$HS/state/ledger.jsonl' ] && [ ! -d '$HS/Work/briefs/jarvis' ] && [ ! -e '$FS/claude-args.txt' ]"

echo "# Morning brief, today" > "$HS/Work/briefs/$DAYS.md"
SWR run > "$FS/run.out" 2>&1
N=$HS/Work/briefs/jarvis/$DAYS-sweep.md
check "run: the note says what was fixed (with the PR), the guess at today, one thing to try, and the friction" "grep -q '^## What I fixed overnight' '$N' && grep -q 'pull/9, merged' '$N' && grep -q 'checkout PR #12' '$N' && grep -q '^- Try: Bind SUPER+ALT+J' '$N' && grep -q 'Hub 500' '$N'"
check "...the fix is in the log as merged, waiting to see if it holds" "jq -s -e 'length == 1 and .[0].key == \"unit-repeat:jarvis-c.service\" and .[0].status == \"merged\" and .[0].held == null' '$HS/state/ledger.jsonl' >/dev/null"
check "...the Claude run only reads (kit pull requests off): no Edit, Write, git or gh, no connector, the person's settings not loaded" "! sed -n '/^--allowedTools\$/,/^--disallowedTools\$/p' '$FS/claude-args.txt' | grep -qE '^(Edit|Write)\\(|^Bash\\((git|gh) ' && sed -n '/^--disallowedTools\$/,/^--add-dir\$/p' '$FS/claude-args.txt' | grep -qx 'mcp__\\*' && grep -A1 -x -- '--setting-sources' '$FS/claude-args.txt' | tail -1 | grep -qx '' && grep -q \"Don't change any files this time (switched off in kit.env)\" '$FS/claude-prompt.txt'"
check "...its brief names the friction, the corrections and the For you count, in plain words" "grep -q 'jarvis-b.service failed 1× right after a boot' '$FS/claude-prompt.txt' && grep -q 'why is the checkout still broken again' '$FS/claude-prompt.txt' && grep -q '26 open' '$FS/claude-prompt.txt' && ! grep -q 'old one here' '$FS/claude-prompt.txt'"
SWR brief > "$FS/brief.out"
check "brief: at most 3 lines plus what was fixed overnight" "[ \$(grep -c '^- ' '$FS/brief.out') = 3 ] && grep -q '^- Fixed overnight: jarvis-c no longer runs' '$FS/brief.out' && grep -q '^- Try: ' '$FS/brief.out'"
check "...and this morning's brief, already made, gets the section once, with one quiet line told" "grep -c '^## Jarvis got better' '$HS/Work/briefs/$DAYS.md' | grep -qx 1 && grep -q '^sweep:$DAYS ' '$FS/tell.log'"
check "the brief prompts and morning-brief carry the sweep's lines" "grep -q '__SWEEP__' '$KIT/modules/core/home/.local/share/brief/prompt.txt' && grep -q '__SWEEP__' '$KIT/modules/work/home/.local/share/brief/prompt-work.txt' && grep -q 'PROMPT=\${PROMPT//__SWEEP__/' '$KIT/modules/core/home/.local/bin/morning-brief'"
check "the brief prompts carry the \"before you ask\" notes, and an \"&\" in a filled-in value stays an \"&\"" "grep -q '__HOWME__' '$KIT/modules/core/home/.local/share/brief/prompt.txt' && grep -q '__HOWME__' '$KIT/modules/work/home/.local/share/brief/prompt-work.txt' && grep -q 'PROMPT//__HOWME__/' '$KIT/modules/core/home/.local/bin/morning-brief' && [ \"\$(grep -nm1 '^shopt -u patsub_replacement' '$KIT/modules/core/home/.local/bin/morning-brief' | cut -d: -f1)\" -lt \"\$(grep -nm1 'PROMPT//__' '$KIT/modules/core/home/.local/bin/morning-brief' | cut -d: -f1)\" ] && [ \"\$(bash -c 'shopt -u patsub_replacement 2>/dev/null; P=\"a __W__ b\"; V=\"R&D\"; echo \"\${P//__W__/\$V}\"')\" = 'a R&D b' ]"

# Learning: a fix whose problem came back after it, and one that held for more than 3 days
python3 - "$HS/state/ledger.jsonl" "$NOWS" <<'PYEOF'
import json, sys
p, now = sys.argv[1], int(sys.argv[2])
rows = [json.loads(l) for l in open(p)]
rows += [{"id": "s1201-1", "ts": now - 2 * 86400, "at": "x", "key": "unit-failing:jarvis-a.service", "kind": "kit", "what": "A retries the Hub", "status": "merged", "held": None},
         {"id": "s1201-2", "ts": now - 4 * 86400, "at": "x", "key": "unit-failing:jarvis-z.service", "kind": "kit", "what": "Z waits for the network", "status": "merged", "held": None}]
open(p, "w").write("".join(json.dumps(r) + "\n" for r in rows))
PYEOF
SWR run --no-ai > /dev/null 2>&1
check "learn: a fix whose problem came back is marked so, one that stayed away for 3 days held" "jq -s -e '(.[] | select(.id == \"s1201-1\") | .held == false) and (.[] | select(.id == \"s1201-2\") | .held == true)' '$HS/state/ledger.jsonl' >/dev/null && grep -q 'A retries the Hub: came back' '$N'"
check "...and jarvis-sweep log says it in words" "SWR log | grep -q 'A retries the Hub  → came back' && SWR log | grep -q 'Z waits for the network  → held'"

# A fix on this computer: a job that ran before its drive was mounted gets a drop-in that waits (and undo takes it back)
FX=$(HOME=$HS JARVIS_SWEEP_STATE="$HS/state" python3 -I -B - "$SW" "$HS" <<'PYEOF'
import importlib.machinery, importlib.util, os, sys
from pathlib import Path
spec = importlib.util.spec_from_loader("sw", importlib.machinery.SourceFileLoader("sw", sys.argv[1])); S = importlib.util.module_from_spec(spec); spec.loader.exec_module(S)
home = sys.argv[2]; (Path(home) / "Work/tool").mkdir(parents=True, exist_ok=True); (Path(home) / "Work/tool/run.sh").write_text("")
S.os.path.ismount = lambda p: str(p) == f"{home}/Work"
S.shutil.which = lambda c: None
f = {"key": "unit-boot-race:jarvis-b.service", "unit": "jarvis-b.service", "why": f"Failed at step EXEC spawning {home}/Work/tool/run.sh: No such file or directory"}
rows = []
r = S.fix_boot_race(f, rows, False)
again = S.fix_boot_race(f, rows, False)
other = S.fix_boot_race({**f, "unit": "jarvis-e.service", "key": "unit-boot-race:jarvis-e.service", "why": "/usr/bin/x: No such file or directory"}, rows, False)
S.save_ledger(rows)
print("ok" if r and r["kind"] == "machine" and again is None and other is None and "mountpoint -q" in Path(r["where"]).read_text() else "bad", r and r["id"])
PYEOF
)
DROP=$HS/.config/systemd/user/jarvis-b.service.d/sweep-wait-for-mount.conf
check "machine fix: the job waits for the drive (once; a missing file on the system drive gets nothing)" "[ '${FX%% *}' = ok ] && grep -q \"mountpoint -q \\\"$HS/Work\\\"\" '$DROP'"
SWR undo "${FX##* }" > "$FS/undo.out" 2>&1
check "...undo takes the drop-in back and the log says so" "[ ! -e '$DROP' ] && jq -s -e '.[] | select(.id == \"${FX##* }\") | .status == \"undone\"' '$HS/state/ledger.jsonl' >/dev/null"
check "...undo refuses a kit change (that's reverted in the kit)" "! SWR undo s1201-1 >/dev/null 2>&1"

# The idle check comes before anything that refreshes the index: the sweep's own look must not make the clone "busy"
git init -q -b dev "$HS/kitclone" && git -C "$HS/kitclone" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
touch -d '-2 hours' "$HS/kitclone/.git/index" "$HS/kitclone/.git/HEAD" "$HS/kitclone/.git/logs/HEAD"
KR=$(HOME=$HS python3 -I -B - "$SW" "$HS/kitclone" <<'PYEOF'
import importlib.machinery, importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_loader("sw", importlib.machinery.SourceFileLoader("sw", sys.argv[1])); S = importlib.util.module_from_spec(spec); spec.loader.exec_module(S)
S.kit_repo = lambda: Path(sys.argv[2]); S.shutil.which = lambda c: None; S.ENV["JARVIS_SWEEP_KIT_PR"] = "1"
a = S.kit_ready()[3]; b = S.kit_ready()[3]
Path(sys.argv[2], ".git/logs/HEAD").touch(); c = S.kit_ready()[3]
print(f"{a}|{b}|{c}")
PYEOF
)
check "kit clone: idle for 2 hours stays idle after the sweep's own look; a fresh branch switch makes it busy" "[ '$KR' = 'no gh command|no gh command|someone used the kit clone in the last 20 minutes' ]"
# Shipping the run's fix: the sweep (not Claude) checks the scrub, pushes, opens the PR into dev and merges it
git init -q --bare "$HS/origin.git" && git -C "$HS/kitclone" remote add origin "$HS/origin.git" && git -C "$HS/kitclone" push -q origin dev
mkdir -p "$HS/kitclone/tests" && printf '#!/bin/sh\nexit 0\n' > "$HS/kitclone/tests/scrub.sh"
git -C "$HS/kitclone" switch -q -c jarvis/sweep-x && git -C "$HS/kitclone" add tests && git -C "$HS/kitclone" -c user.name=t -c user.email=t@example.com commit -q -m "Job X stops repeating itself"
git -C "$HS/kitclone" switch -q -c jarvis/sweep-y && git -C "$HS/kitclone" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m "Y"
printf '#!/bin/sh\necho "$*" >> "%s/gh.log"\ncase "$*" in "pr create"*) echo https://github.com/example/kit/pull/77 ;; esac\n' "$FS" > "$FS/bin/gh"; chmod +x "$FS/bin/gh"
SH=$(HOME=$HS PATH="$FS/bin:$PATH" python3 -I -B - "$SW" "$HS/kitclone" <<'PYEOF'
import importlib.machinery, importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_loader("sw", importlib.machinery.SourceFileLoader("sw", sys.argv[1])); S = importlib.util.module_from_spec(spec); spec.loader.exec_module(S)
repo = Path(sys.argv[2]); S.git(repo, "fetch", "-q", "origin")
good = {"fixed": [{"key": "unit-repeat:x", "what": "X stops repeating", "tests": "unrelated", "note": "mac.sh"}]}
bad = {"fixed": [{"key": "unit-repeat:y", "what": "Y", "tests": "failed"}]}
S.kit_ship(repo, "jarvis/sweep-x", good); S.kit_ship(repo, "jarvis/sweep-y", bad)
g, b = good["fixed"][0], bad["fixed"][0]
print(f"{g['pr']}|{g['merged']}|{b.get('pr')}|{b.get('merged')}|{'not merged' in b['what']}")
PYEOF
)
check "ship: a fix with passing (or only unrelated failing) tests is pushed and opened into dev, not merged by the sweep itself (JARVIS_SWEEP_KIT_MERGE is off by default); a failed one stays on its branch" "[ '$SH' = 'https://github.com/example/kit/pull/77|False||False|True' ] && git -C '$HS/origin.git' rev-parse -q --verify jarvis/sweep-x >/dev/null && ! git -C '$HS/origin.git' rev-parse -q --verify jarvis/sweep-y >/dev/null && grep -q '^pr create --base dev --head jarvis/sweep-x --title Job X stops repeating itself' '$FS/gh.log' && ! grep -q '^pr merge' '$FS/gh.log'"
SM=$(HOME=$HS PATH="$FS/bin:$PATH" JARVIS_SWEEP_KIT_MERGE=1 python3 -I -B - "$SW" "$HS/kitclone" <<'PYEOF'
import importlib.machinery, importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_loader("sw", importlib.machinery.SourceFileLoader("sw", sys.argv[1])); S = importlib.util.module_from_spec(spec); spec.loader.exec_module(S)
repo = Path(sys.argv[2])
S.git(repo, "switch", "-q", "jarvis/sweep-x"); S.git(repo, "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "--allow-empty", "-m", "X again")
good = {"fixed": [{"key": "unit-repeat:x", "what": "X stops repeating", "tests": "passed"}]}
S.kit_ship(repo, "jarvis/sweep-x", good); print(f"{good['fixed'][0]['pr']}|{good['fixed'][0]['merged']}")
PYEOF
)
check "...with JARVIS_SWEEP_KIT_MERGE=1 in kit.env the sweep merges its own pull request into dev" "[ '$SM' = 'https://github.com/example/kit/pull/77|True' ] && grep -q '^pr merge https://github.com/example/kit/pull/77 --merge' '$FS/gh.log'"
check "...and the Claude run itself may not push or use gh" "grep -q '\"Bash(git push:\*)\", \"Bash(gh:\*)\"' '$SW'"
printf 'JARVIS_SWEEP="0"\n' >> "$HS/.config/jarvis/kit.env"; rm -f "$FS/claude-args.txt"
check "JARVIS_SWEEP=0 switches it off" "SWR run | grep -q 'switched off' && [ ! -e '$FS/claude-args.txt' ]"
check "the timer is on by default (core module), daily, low priority, and the Agents tab finds its note" "grep -q 'jarvis-sweep.timer' '$KIT/modules/core/module.conf' && grep -q '^Persistent=true' '$KIT/modules/core/home/.config/systemd/user/jarvis-sweep.timer' && grep -q '^CPUWeight=10' '$KIT/modules/core/home/.config/systemd/user/jarvis-sweep.service' && grep -q '\"sweep\": str(BRIEFS / \"jarvis/\\*-sweep.md\")' '$KIT/modules/core/home/.local/bin/jarvis-agents'"
unset SH KR HS FS SW NOWS DAYS TS OLD N FX DROP keys
