# shellcheck shell=bash
# tests/tidy.sh — sourced by tests/run.sh (uses its ok/bad/check, $KIT, $T). Drives jarvis-tidy in a throwaway HOME
# against a throwaway repo with a bare "origin" and its own temp folder: nothing of yours is looked at or removed.
echo "== jarvis-tidy (finished worktrees and old temp files go; anything unsaved, in use or named by an agent stays)"
HY=$T/home-tidy; TY=$KIT/modules/core/home/.local/bin/jarvis-tidy; RY=$HY/Work/app; WY=$HY/Work
mkdir -p "$HY/Work" "$HY/.local/bin" "$HY/tmp/old-dir" "$HY/tmp/busy-dir" "$HY/tmp/empty-dir"
gy() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=dev "$@" >/dev/null 2>&1; }
gy init -q --bare "$T/tidy-origin.git"
gy clone -q "$T/tidy-origin.git" "$RY"
echo base > "$RY/a.txt"; gy -C "$RY" add -A; gy -C "$RY" commit -qm base; gy -C "$RY" push -q origin HEAD:dev
gy -C "$RY" branch -q -u origin/dev
# wt NAME [commit] [push] [merge]: a linked worktree beside the repo, on its own branch
wt() {
  local n=$1; gy -C "$RY" worktree add -q -b "b-$n" "$WY/$n" origin/dev
  [[ " $* " == *" commit "* ]] && { echo "$n" > "$WY/$n/$n.txt"; gy -C "$WY/$n" add -A; gy -C "$WY/$n" commit -qm "$n"; }
  [[ " $* " == *" push "* ]] && gy -C "$WY/$n" push -q origin "b-$n"
  [[ " $* " == *" merge "* ]] && { gy -C "$RY" merge -q --no-ff -m "merge $n" "b-$n"; gy -C "$RY" push -q origin HEAD:dev; }
  return 0
}
# aged NAME DAYS: as if nobody had touched the worktree for that long
aged() {
  local n=$1 ts=$(( $(date +%s) - $2 * 86400 )) f
  for f in "$WY/$n" "$RY/.git/worktrees/$n/HEAD" "$RY/.git/worktrees/$n/index" "$RY/.git/worktrees/$n/ORIG_HEAD" "$RY/.git/worktrees/$n/logs/HEAD"; do
    [ -e "$f" ] && touch -d "@$ts" "$f"
  done
}
wt done-merged commit push merge;  aged done-merged 2
wt fresh-merged commit push merge                      # merged, but touched a moment ago
wt old-pushed commit push;         aged old-pushed 9   # not merged, pushed, a week and more old
wt young-pushed commit push;       aged young-pushed 2
wt unpushed commit;                aged unpushed 30
wt dirty commit push merge;        echo wip > "$WY/dirty/wip.txt"; aged dirty 30
wt standing commit push merge;     aged standing 30
printf '#!/bin/sh\ncd "$HOME/Work/standing" && echo run\n' > "$HY/.local/bin/jarvis-my-agent"
wt in-use commit push merge;       aged in-use 30
( cd "$WY/in-use" && exec sleep 300 ) & TY_PID=$!
echo '*.log' >> "$RY/.git/info/exclude"; echo x > "$WY/done-merged/ignored.log"; aged done-merged 2   # an ignored file doesn't make it unsaved work
old=$(( $(date +%s) - 5 * 86400 ))
echo x > "$HY/tmp/old-file"; echo x > "$HY/tmp/old-dir/f"; echo x > "$HY/tmp/busy-dir/f"; echo x > "$HY/tmp/new-file"; echo x > "$HY/tmp/db-wal"
touch -d "@$old" "$HY/tmp/old-file" "$HY/tmp/old-dir/f" "$HY/tmp/old-dir" "$HY/tmp/busy-dir" "$HY/tmp/empty-dir" "$HY/tmp/db-wal"
RT() { HOME=$HY TMPDIR=$HY/tmp JARVIS_TIDY_TMP_DIRS=$HY/tmp JARVIS_WORK_DIR= "$TY" "$@"; }
sleep 1   # the process in in-use is up
out=$(RT --dry 2>&1); rc=$?
check "--dry: exits 0, says what would go and why the rest stays, and removes nothing" "[ $rc = 0 ] && grep -q 'would remove 2 finished worktrees and 2 old temp items' <<<\"\$out\" && grep -q 'kept .*standing.*named in jarvis-my-agent' <<<\"\$out\" && [ -d '$WY/done-merged' ] && [ -e '$HY/tmp/old-file' ]"
check "--dry leaves the worktrees' clocks alone (looking isn't touching)" "[ \$(( \$(date +%s) - \$(stat -c %Y '$RY/.git/worktrees/done-merged/index') )) -gt 86400 ]"
out=$(RT -v 2>&1); rc=$?
check "a worktree whose work is in dev and that sat a day goes, its ignored files with it; its branch stays" "[ $rc = 0 ] && [ ! -e '$WY/done-merged' ] && git -C '$RY' rev-parse -q --verify b-done-merged >/dev/null"
check "one that is pushed but not merged goes after a week, not before" "[ ! -e '$WY/old-pushed' ] && [ -d '$WY/young-pushed' ] && git -C '$RY' rev-parse -q --verify b-old-pushed >/dev/null"
check "merged work touched a moment ago stays" "[ -d '$WY/fresh-merged' ] && grep -q 'kept .*fresh-merged.*goes after' <<<\"\$out\""
check "uncommitted changes and commits that aren't on a remote always stay, however old" "[ -e '$WY/dirty/wip.txt' ] && [ -d '$WY/unpushed' ] && grep -q \"kept .*dirty.*aren't committed\" <<<\"\$out\" && grep -q \"kept .*unpushed.*aren't on a remote\" <<<\"\$out\""
check "a worktree one of your scripts names stays (an agent comes back to it)" "[ -d '$WY/standing' ]"
check "a worktree a process is working in stays" "[ -d '$WY/in-use' ] && grep -q 'kept .*in-use.*in use' <<<\"\$out\""
check "the repo's own checkout is never touched, and git no longer lists what went" "[ -f '$RY/a.txt' ] && [ \"\$(git -C '$RY' worktree list | wc -l)\" = 7 ]"
check "temp: old files and folders go; new ones, a folder with nothing in it and a database's side file stay" "[ ! -e '$HY/tmp/old-file' ] && [ ! -e '$HY/tmp/old-dir' ] && [ -e '$HY/tmp/new-file' ] && [ -d '$HY/tmp/empty-dir' ] && [ -e '$HY/tmp/db-wal' ]"
echo x > "$HY/tmp/busy-dir/just-now"
touch -d "@$old" "$HY/tmp/busy-dir"
check "temp: an old folder with something new inside stays; a second run finds nothing to do" "RT | grep -q 'nothing to remove' && [ -e '$HY/tmp/busy-dir/f' ]"
kill "$TY_PID" 2>/dev/null; wait "$TY_PID" 2>/dev/null
echo y > "$HY/tmp/older"; touch -d "@$old" "$HY/tmp/older"
check "JARVIS_TIDY_TMP=0 leaves temp files alone; -q prints nothing" "[ -z \"\$(JARVIS_TIDY_TMP=0 RT -q)\" ] && [ -e '$HY/tmp/older' ]"
check "an unknown option is refused before anything is looked at" "! RT --force 2>/dev/null && [ -e '$HY/tmp/older' ]"
check "its timer is installed but off until switched on, and left out on Windows" "grep -q 'UNITS_OPTIONAL=.*jarvis-tidy.timer' modules/core/module.conf && ! grep -q 'UNITS_ENABLE=.*jarvis-tidy' modules/core/module.conf && grep -qx '.local/bin/jarvis-tidy' modules/windows/skip"
