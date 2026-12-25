# shellcheck shell=bash
# tests/claim.sh — sourced by tests/run.sh: an agent that is on on several computers runs on one of them each hour
# (jarvis-claim). Two pretend computers (two HOMEs) and one shared repository, through both launchers: the condition
# systemd runs (the drop-in's own line) and the file every job on a Mac reads first (launchd.py's ran.sh).
CL=$T/claim; REMOTE=$CL/shop.git; mkdir -p "$CL/fake"; git init -q --bare "$REMOTE"
printf '#!/bin/sh\necho "$COMPUTER.local"\n' > "$CL/fake/scutil"; printf '#!/bin/sh\nexit 1\n' > "$CL/fake/gh"; chmod +x "$CL/fake"/*
for c in desk laptop; do
  h=$CL/$c; mkdir -p "$h/.local/bin" "$h/.config/systemd/user" "$h/.config/jarvis/routines" "$h/.local/share/jarvis/mac" "$h/.local/state/jarvis/mac" "$h/Work/shop"
  cp "$KIT/modules/core/home/.local/bin/jarvis-claim" "$h/.local/bin/"; cp "$KIT/modules/mac/home/.local/share/jarvis/mac/launchd.py" "$h/.local/share/jarvis/mac/"
  git -C "$h/Work/shop" init -q; git -C "$h/Work/shop" remote add origin "$REMOTE"
  printf '#!/usr/bin/env bash\necho "$1" >> ~/ran\n' > "$h/.local/bin/tidy"; chmod +x "$h/.local/bin/tidy"
  for a in tidy sweepup mac1 mac2 mac3; do
    printf '[Service]\nType=oneshot\nWorkingDirectory=%%h/Work/shop\nExecStart=%%h/.local/bin/tidy %s\n' "$a" > "$h/.config/systemd/user/jarvis-$a.service"
    printf '[Timer]\nOnCalendar=hourly\n' > "$h/.config/systemd/user/jarvis-$a.timer"; echo "jarvis-$a.timer" >> "$h/.local/state/jarvis/mac/units-enabled"
  done
  HOME=$h python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import launchd; launchd.write_ran_sh()' "$h/.local/share/jarvis/mac"
done
ON() { local c=$1; shift; env COMPUTER="$c" HOME="$CL/$c" PATH="$CL/fake:$CL/$c/.local/bin:$PATH" "$@"; }
COND=$(sed -n "s/^ExecCondition=\/bin\/sh -c '\(.*\)'\$/\1/p" "$KIT/modules/core/home/.config/systemd/user/jarvis-.service.d/one-computer.conf")
FIRED=0
linux() {   # linux COMPUTER AGENT [TRIGGER [FIRED]]: what systemd does with jarvis-AGENT.service, with the drop-in's own command
  local cmd=$COND trig=${3-jarvis-$2.timer} at=${4:-$((++FIRED))$RANDOM}
  cmd=${cmd//%h/$CL/$1}; cmd=${cmd//%N/jarvis-$2}; cmd=${cmd//\$\$/\$}
  ON "$1" env TRIGGER_UNIT="$trig" TRIGGER_TIMER_REALTIME_USEC="$at" /bin/sh -c "$cmd" >> "$CL/$1/$2.log" 2>&1 && ON "$1" "$CL/$1/.local/bin/tidy" "$2"; return 0
}
mac() {   # mac COMPUTER AGENT: what launchd does
  ON "$1" env BASH_ENV="$CL/$1/.local/state/jarvis/mac/ran.sh" JARVIS_RAN="$CL/$1/.local/state/jarvis/ran/jarvis-$2" bash "$CL/$1/.local/bin/tidy" "$2" >> "$CL/$1/$2.log" 2>&1
}
runs() { cat "$CL"/{desk,laptop}/ran 2>/dev/null | grep -cx "$1"; }
refs() { git -C "$REMOTE" for-each-ref --format='%(refname)'; }
fresh() {   # nobody has run or claimed anything yet
  rm -f "$CL"/{desk,laptop}/ran "$CL"/{desk,laptop}/*.log; rm -rf "$CL"/{desk,laptop}/.local/state/jarvis/{claims.git,claims-asked}
  git -C "$REMOTE" for-each-ref --format='delete %(refname)' | git -C "$REMOTE" update-ref --stdin
}
[ "$(date +%M)" = 59 ] && [ "$(date +%S)" -ge 20 ] && sleep 41   # both computers must be asked in the same hour

once=0; for i in 1 2 3 4 5; do
  fresh; linux desk tidy & p1=$!; linux laptop tidy & p2=$!; wait "$p1" "$p2"; [ "$(runs tidy)" = 1 ] && once=$((once+1))
done
check "two computers with the same hour's run, at the same moment (Linux): exactly one runs, five times out of five" "[ $once = 5 ]"
won=desk; lost=laptop; [ -f "$CL/laptop/ran" ] && { won=laptop; lost=desk; }
check "...the other says in its log which computer has it, and stops without a failure" "grep -qx \"jarvis-claim: $won has this hour's run of tidy; nothing to do here.\" '$CL/$lost/tidy.log'"
check "...the claim is refs/jarvis/runs/<id>/<hour in UTC>, and nothing else in the repository or the checkout changed" "refs | grep -qE '^refs/jarvis/runs/tidy/[0-9]{10}\$' && [ \"\$(refs | wc -l)\" -eq 1 ] && [ -z \"\$(git -C '$CL/$won/Work/shop' for-each-ref)\" ]"
python3 - "$KIT/modules/core/home/.local/bin/jarvis-agents" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("agents", sys.argv[1]); m = importlib.util.module_from_spec(importlib.util.spec_from_loader("agents", l)); l.exec_module(m)
state = lambda r: m.merge({"last": 100, "enabled": True}, {"ActiveState": "inactive", "Result": r}, None, {})["state"]
assert (state("exec-condition"), state("exit-code"), state("success")) == ("ok", "failed", "ok")
PY
rc=$?; check "...and Jarvis Chat's Agents tab doesn't show that computer's agent as failed" "[ $rc = 0 ]"
linux "$won" tidy; check "...the computer that has the hour goes on with it (an agent every ten minutes)" "[ \"\$(runs tidy)\" = 2 ] && [ ! -f '$CL/$lost/ran' ]"
linux "$lost" tidy ""; check "a run started by hand runs, whoever has the hour" "[ \"\$(grep -cx tidy '$CL/$lost/ran')\" = 1 ]"
linux "$lost" tidy jarvis-tidy.timer 777; n1=$(runs tidy); linux "$lost" tidy jarvis-tidy.timer 777
check "...also right after a skipped run, when systemd still names that old firing" "[ $n1 = 3 ] && [ \"\$(runs tidy)\" = 4 ]"
linux "$lost" tidy jarvis-tidy.path; check "...and so does one a watched folder started" "[ \"\$(runs tidy)\" = 5 ]"
linux "$lost" sweepup; check "another agent has its own claim" "[ \"\$(runs sweepup)\" = 1 ]"

once=0; for a in mac1 mac2 mac3; do mac desk $a & p1=$!; mac laptop $a & p2=$!; wait "$p1" "$p2"; [ "$(runs $a)" = 1 ] && once=$((once+1)); done
check "the same on a Mac: exactly one runs, three times out of three, and the other's log names it" "[ $once = 3 ] && cat '$CL'/*/mac3.log | grep -qE '^jarvis-claim: (desk|laptop) has this hour.s run of mac3'"
fresh; linux desk tidy; mac laptop tidy; check "a Linux computer and a Mac share the hour too" "[ \"\$(runs tidy)\" = 1 ] && [ -f '$CL/desk/ran' ]"
mkdir -p "$CL/laptop/.local/state/jarvis/mac/byhand"; touch "$CL/laptop/.local/state/jarvis/mac/byhand/jarvis-tidy"; mac laptop tidy; n1=$(runs tidy); mac laptop tidy
check "...started by hand on the Mac it runs, once: the next scheduled one asks again" "[ $n1 = 2 ] && [ \"\$(runs tidy)\" = 2 ]"
HOME="$CL/desk" python3 - "$CL/desk/.local/share/jarvis/mac" 2> "$CL/launchd.err" <<'PY'
import sys, os
sys.path.insert(0, sys.argv[1])
import launchd as L
L.launchctl = lambda *a, **k: type("R", (), dict(returncode=0, stdout="", stderr=""))()
L.start("jarvis-tidy"); mark = L.BYHAND / "jarvis-tidy"
assert mark.exists(); mark.unlink()
t = ["jarvis-tidy.timer"]; p = os.path.expanduser("~/.local/bin/tidy"); s = open(p).read()
assert L.build("jarvis-tidy", t, path="/bin")["ProgramArguments"] == [p, "tidy"]
open(p, "w").write("#!/usr/bin/env python3\n")
assert L.build("jarvis-tidy", t, path="/bin")["ProgramArguments"] == ["/bin/bash", "-c", 'exec "$@"', "jarvis-tidy", p, "tidy"]
open(p, "w").write(s)
PY
rc=$?; check "...the Mac's start by hand leaves that mark; a script that isn't bash is started so that it asks as well" "[ $rc = 0 ]"

# no answer is not a "no"
fresh; linux desk tidy; mv "$REMOTE" "$REMOTE.away"; linux laptop tidy; mac laptop mac1; mv "$REMOTE.away" "$REMOTE"
check "the repository can't be reached: it runs as usual, and the log says the check was skipped" "[ \"\$(runs tidy)\" = 2 ] && [ \"\$(runs mac1)\" = 1 ] && grep -q 'that check was skipped; running as usual' '$CL/laptop/tidy.log'"
fresh; printf '#!/bin/sh\nexit 1\n' > "$REMOTE/hooks/pre-receive"; chmod +x "$REMOTE/hooks/pre-receive"; linux laptop tidy; rm "$REMOTE/hooks/pre-receive"
check "no right to push: the same" "[ \"\$(runs tidy)\" = 1 ] && grep -q 'that check was skipped' '$CL/laptop/tidy.log' && [ -z \"\$(refs)\" ]"
python3 - "$CL/port" <<'PY' &
import http.server, sys
class A(http.server.BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(401); self.send_header("WWW-Authenticate", 'Basic realm="x"'); self.end_headers()
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), A); open(sys.argv[1], "w").write(str(s.server_port)); s.serve_forever()
PY
web=$!; for _ in $(seq 50); do [ -s "$CL/port" ] && break; sleep 0.1; done
git -C "$CL/laptop/Work/shop" remote set-url origin "http://127.0.0.1:$(cat "$CL/port")/shop.git"
fresh; no_proxy=127.0.0.1 linux laptop tidy </dev/null; kill "$web"; wait "$web" 2>/dev/null; git -C "$CL/laptop/Work/shop" remote set-url origin "$REMOTE"
check "no login: the same, and nothing waits for a password" "[ \"\$(runs tidy)\" = 1 ] && grep -q 'that check was skipped' '$CL/laptop/tidy.log'"
fresh; linux desk tidy; mv "$CL/laptop/.local/bin/jarvis-claim" "$CL/away"; linux laptop tidy; mac laptop mac1; mv "$CL/away" "$CL/laptop/.local/bin/jarvis-claim"
check "without jarvis-claim every run goes ahead" "[ \"\$(runs tidy)\" = 2 ] && [ \"\$(runs mac1)\" = 1 ]"
fresh; echo '{}' > "$CL/desk/.local/state/jarvis/paused"; linux desk tidy; rm "$CL/desk/.local/state/jarvis/paused"
check "a computer where Jarvis is paused leaves the hour to the others" "[ -z \"\$(refs)\" ]"

# claims older than two days go; nothing else does
fresh; w=$CL/desk/Work/shop; c=$(git -C "$w" -c user.name=x -c user.email=x@localhost commit-tree "$(git -C "$w" mktree </dev/null)" -m x)
H49=$(date -u -d '49 hours ago' +%Y%m%d%H); H47=$(date -u -d '47 hours ago' +%Y%m%d%H)
git -C "$w" -c push.negotiate=false push -q "$REMOTE" "$c:refs/heads/main" "$c:refs/heads/runs/tidy/$H49" "$c:refs/tags/v1" "$c:refs/jarvis/other/$H49" "$c:refs/jarvis/runs/tidy/$H49" "$c:refs/jarvis/runs/sweepup/$H49" "$c:refs/jarvis/runs/tidy/$H47" "$c:refs/jarvis/runs/tidy/notes"
linux desk tidy; refs | sort > "$CL/kept"
printf '%s\n' refs/heads/main "refs/heads/runs/tidy/$H49" refs/tags/v1 "refs/jarvis/other/$H49" "refs/jarvis/runs/tidy/$H47" refs/jarvis/runs/tidy/notes "refs/jarvis/runs/tidy/$(date -u +%Y%m%d%H)" | sort > "$CL/expected"
check "claims older than two days are deleted, any agent's; newer ones, branches, tags and other refs stay" "cmp -s '$CL/kept' '$CL/expected'"

# which repository
W=$CL/desk; U=$W/.config/systemd/user; J=$W/.config/jarvis
unit() { printf '[Service]\nExecStart=%s\n' "$2" > "$U/jarvis-$1.service"; printf '[Timer]\nOnCalendar=hourly\n' > "$U/jarvis-$1.timer"; }
git -C "$W" init -q; git -C "$W" remote add origin https://github.com/acme/dotfiles.git
mkdir -p "$W/Work/site" "$W/Work/kit/modules/core/home/.local/bin"; git -C "$W/Work/site" init -q; git -C "$W/Work/site" remote add origin "${ssh_user:=git}@github.com:acme/site.git"
git -C "$W/Work/kit" init -q; git -C "$W/Work/kit" remote add origin https://github.com/acme/kit.git; touch "$W/Work/kit/install.sh" "$W/Work/kit/modules/core/home/.local/bin/jarvis-claim"
printf '#!/bin/sh\n' > "$W/Work/site/report"; ln -s "$W/Work/site/report" "$W/.local/bin/jarvis-report"; ln -s "$W/Work/kit/install.sh" "$W/.local/bin/jarvis-ofkit"
unit eod '%h/.local/bin/tidy eod'; unit report '%h/.local/bin/jarvis-report --daily'; unit ofkit '%h/.local/bin/jarvis-ofkit'
unit routine-inbox '%h/.local/bin/jarvis-routine run inbox --scheduled'; echo '{"id":"inbox","cwd":"~/Work/site"}' > "$J/routines/inbox.json"
unit shop '%h/.local/bin/jarvis-agent run shop "look around"'; echo '{"shop":{"repo":"~/Work/shop"}}' > "$J/agents.json"
unit named '%h/.local/bin/tidy'; unit off '%h/.local/bin/jarvis-report'; echo '{"named":"acme/other","off":false}' > "$J/agent-repos.json"
ON desk jarvis-claim list > "$CL/list"; at() { awk -v i="$1" '$1 == i {print $2}' "$CL/list"; }
check "the repository: a routine's folder, a product agent's, the script's own, or what agent-repos.json says; gh's login needs https" "[ \"\$(at routine-inbox) \$(at shop) \$(at report) \$(at named)\" = 'https://github.com/acme/site.git $REMOTE https://github.com/acme/site.git https://github.com/acme/other.git' ]"
linux desk eod
check "an agent without one (your home folder and the kit don't count, nor one set to false) runs everywhere, as before" "[ \"\$(at eod)\$(at ofkit)\$(at off)\" = '---' ] && [ ! -s '$W/eod.log' ] && grep -qx eod '$W/ran'"
