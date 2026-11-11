#!/bin/sh
# Called as ExecStop= for jarvis-agent-*.service (see ~/.config/systemd/user/jarvis-agent-.service.d/browser-cleanup.conf).
# Chromium moves itself into its own app-org.chromium.Chromium-<pid>.scope, so when an agent job is stopped it is NOT
# killed with the job's cgroup: Playwright's pipe closes under it and it aborts (SIGABRT core dump, 2026-11-09).
# Fix: before systemd SIGTERMs the job, ask any Chromium started by a process in this job to shut down cleanly.
cg=$(cut -d: -f3 /proc/self/cgroup)
procs=/sys/fs/cgroup$cg/cgroup.procs
[ -r "$procs" ] || exit 0
pids=""
for p in $(cat "$procs"); do
  for c in $(pgrep -P "$p" -x chromium); do pids="$pids $c"; done
done
[ -n "$pids" ] || exit 0
kill -TERM $pids 2>/dev/null
i=0
while [ $i -lt 20 ]; do   # up to 5 s for a clean exit
  alive=""
  for c in $pids; do kill -0 "$c" 2>/dev/null && alive="$alive $c"; done
  [ -n "$alive" ] || exit 0
  sleep 0.25; i=$((i+1))
done
kill -KILL $alive 2>/dev/null   # last resort: still no core dump, unlike the pipe-close abort
exit 0
