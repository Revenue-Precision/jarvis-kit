#!/bin/sh
# Called as ExecStop= for every user service (see ~/.config/systemd/user/service.d/jarvis-browser-cleanup.conf).
# Chromium moves itself into its own app-org.chromium.Chromium-<pid>.scope, so when an agent job is stopped it is NOT
# killed with the job's cgroup: Playwright's pipe closes under it and it aborts (SIGABRT core dump, 2026-11-09).
# Fix: before systemd SIGTERMs the job, ask any automation Chromium (remote-debugging, i.e. Playwright/CDP) started by
# a process in this job to shut down cleanly. Your normal desktop Chromium has no --remote-debugging-* flag and is
# never matched.
# 2026-11-12: was a drop-in for jarvis-agent-*.service only; an ad-hoc `systemd-run` job
# escaped it and its browser aborted the same way, so it now applies to all user services.
cg=$(cut -d: -f3 /proc/self/cgroup)
procs=/sys/fs/cgroup$cg/cgroup.procs
[ -r "$procs" ] || exit 0
pids=""
for p in $(cat "$procs"); do
  for c in $(pgrep -P "$p" -f '(chromium|chrome|headless_shell)[^ ]* .*--remote-debugging-(pipe|port)'); do pids="$pids $c"; done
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
