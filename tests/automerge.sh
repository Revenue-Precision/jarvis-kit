# shellcheck shell=bash
# tests/automerge.sh — sourced by tests/run.sh (uses its ok/bad/check, $KIT, $T). Drives jarvis-kit-automerge in a
# throwaway HOME against a throwaway kit repo (a bare "origin" and a clone of it as the person's checkout) and a fake
# gh: nothing real on GitHub is read or changed.
echo "== jarvis-kit-automerge (team PRs merged once tests pass; the checkout is never touched; one machine only)"
HA=$T/home-automerge; FA=$T/fake-automerge; AM=$KIT/modules/core/home/.local/bin/jarvis-kit-automerge
mkdir -p "$HA/.config/jarvis" "$FA/bin"
ORIGIN=$FA/origin.git; CO=$HA/Work/jarvis-kit
gq() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=dev "$@" >/dev/null 2>&1; }
gq init -q --bare "$ORIGIN"
gq clone -q "$ORIGIN" "$FA/seed"; S=$FA/seed
mkdir -p "$S/tests"
# the kit's own tests, as the PR's export runs them: they fail when the PR adds a file named FAIL, and count runs
printf '#!/usr/bin/env bash\nexit 0\n' > "$S/tests/scrub.sh"
# they also fail when an export-ignore path is missing: `git archive` drops those, and 88 kit tests failed that way
printf '#!/usr/bin/env bash\necho run >> "%s/runs.log"\n[ -e private/keep.txt ] || { echo "export dropped private/"; exit 1; }\n[ ! -e FAIL ] || { echo "1 failed"; exit 1; }\necho "RESULT: ok"\n' "$FA" > "$S/tests/run.sh"
mkdir -p "$S/private"; echo kept > "$S/private/keep.txt"; echo 'private/ export-ignore' > "$S/.gitattributes"
echo base > "$S/x.txt"
gq -C "$S" add -A; gq -C "$S" commit -qm base; gq -C "$S" push -q origin HEAD:dev
br() { gq -C "$S" switch -q -c "$1" origin/dev 2>/dev/null || gq -C "$S" switch -q -c "$1" dev; eval "$2"; gq -C "$S" add -A; gq -C "$S" commit -qm "$1"; gq -C "$S" push -q origin "$1"; gq -C "$S" switch -q dev; }
br pass 'echo new > "$S/a.txt"'
br fail 'touch "$S/FAIL"'
br clash 'echo theirs > "$S/x.txt"'
br outsider 'echo x > "$S/o.txt"'
echo ours > "$S/x.txt"; gq -C "$S" commit -qam "dev moves on"; gq -C "$S" push -q origin dev
# the person's checkout: on dev, with an uncommitted edit; its origin looks like GitHub (insteadOf maps it to the bare repo)
gq clone -q "$ORIGIN" "$CO"
git -C "$CO" config url."$ORIGIN".insteadOf https://github.com/example/kit.git
git -C "$CO" remote set-url origin https://github.com/example/kit.git
echo "my unsaved work" >> "$CO/x.txt"
co_state() { echo "$(git -C "$CO" rev-parse --abbrev-ref HEAD) $(git -C "$CO" rev-parse HEAD) $(git -C "$CO" status --porcelain | md5sum)"; }
BEFORE=$(co_state)
# fake gh: the open PRs are lines in $FA/prs ("number author head base"); everything it is asked goes to gh.log
cat > "$FA/bin/gh" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$FA/gh.log"
case "\$1 \$2" in
  "api repos/example/kit/collaborators") printf 'alice\nbob\n' ;;
  "pr list") cat "$FA/prs" ;;
  "pr view") cat "$FA/comments-\$5" 2>/dev/null ;;
  "pr comment") echo "\$7" >> "$FA/comments-\$5" ;;
  "pr merge") ;;
  *) exit 1 ;;
esac
EOF
printf '#!/bin/sh\nexit 0\n' > "$FA/bin/notify-send"; chmod +x "$FA/bin/gh" "$FA/bin/notify-send"
printf '1 alice pass dev\n2 bob fail dev\n3 alice clash dev\n4 mallory outsider dev\n' > "$FA/prs"
AMR() { HOME=$HA PATH="$FA/bin:$PATH" TMPDIR=$FA "$AM" "$@"; }

check "--help prints its usage and starts nothing" "out=\$(HOME=$FA/nohome '$AM' --help) && grep -q 'one machine only\\|ONE machine only' <<<\"\$out\" && grep -q JARVIS_KIT_AUTOMERGE <<<\"\$out\" && [ ! -e '$FA/nohome' ]"
printf 'JARVIS_WORK_DIR="%s/Work"\n' "$HA" > "$HA/.config/jarvis/kit.env"
AMR
check "off unless kit.env says JARVIS_KIT_AUTOMERGE=1: gh is never asked, nothing is tested" "[ ! -e '$FA/gh.log' ] && [ ! -e '$FA/runs.log' ]"
printf 'JARVIS_KIT_AUTOMERGE="1"\n' >> "$HA/.config/jarvis/kit.env"
AMR; L=$HA/.local/share/jarvis/jarvis-kit-automerge.log
check "the repository comes from the checkout's origin (no setting needed)" "grep -q '^api repos/example/kit/collaborators' '$FA/gh.log' && grep -q '^pr list -R example/kit' '$FA/gh.log'"
check "the tested copy is the whole tree, export-ignore paths included (not a git archive)" "! grep -q 'export dropped' '$HA/.local/share/jarvis/jarvis-kit-automerge.log' && grep -q '#1 by alice: tests passed, merged' '$L'"
check "a team PR whose tests pass is merged (and its branch deleted)" "grep -qx 'pr merge -R example/kit 1 --merge --delete-branch' '$FA/gh.log' && grep -q '#1 by alice: tests passed, merged' '$L'"
check "a team PR whose tests fail isn't merged and gets one comment with the last line" "! grep -q '^pr merge -R example/kit 2' '$FA/gh.log' && grep -qx 'automerge: tests failed, so not merged. Last line: 1 failed' '$FA/comments-2'"
check "a PR that conflicts with its base isn't tested or merged and gets the conflicts comment" "! grep -q '^pr merge -R example/kit 3' '$FA/gh.log' && grep -q '^automerge: conflicts with dev' '$FA/comments-3' && grep -q '#3: conflicts with dev' '$L'"
check "a PR by someone outside the team is left alone" "! grep -q 'example/kit 4' '$FA/gh.log' && grep -q '#4 by mallory: not on the team, skipped' '$L'"
check "the checkout keeps its branch, commit and uncommitted edit" "[ \"\$(co_state)\" = '$BEFORE' ] && grep -q 'my unsaved work' '$CO/x.txt'"
check "tests ran on an export that is gone afterwards (2 runs: pass and fail)" "[ \$(wc -l < '$FA/runs.log') = 2 ] && [ -z \"\$(ls -d '$FA'/jkm-tests.* 2>/dev/null)\" ]"
printf '2 bob fail dev\n3 alice clash dev\n' > "$FA/prs"; : > "$FA/gh.log"
AMR
check "a PR already tested at the same head and base isn't tested again, nor commented on twice" "[ \$(wc -l < '$FA/runs.log') = 2 ] && [ \$(wc -l < '$FA/comments-2') = 1 ] && [ \$(wc -l < '$FA/comments-3') = 1 ] && ! grep -q '^pr comment' '$FA/gh.log'"
gq -C "$S" switch -q fail; gq -C "$S" rm -q FAIL; gq -C "$S" commit -qm fixed; gq -C "$S" push -q origin fail; gq -C "$S" switch -q dev
AMR
check "...but a new commit on it is: fixed, it is tested again and merged" "[ \$(wc -l < '$FA/runs.log') = 3 ] && grep -qx 'pr merge -R example/kit 2 --merge --delete-branch' '$FA/gh.log'"
check "the checkout still hasn't moved" "[ \"\$(co_state)\" = '$BEFORE' ]"
HD=$FA/home-dry; mkdir -p "$HD/.config/jarvis"
DRY0=$(HOME=$HD JARVIS_TEAM=1 "$KIT/install.sh" --dry-run --yes --modules core 2>&1 | grep 'enable --now')
printf 'JARVIS_KIT_AUTOMERGE="1"\n' > "$HD/.config/jarvis/kit.env"
DRY1=$(HOME=$HD JARVIS_TEAM=1 "$KIT/install.sh" --dry-run --yes --modules core 2>&1 | grep 'enable --now')
check "its timer is off in a team install by default, and on only with JARVIS_KIT_AUTOMERGE=1 in kit.env" "! grep -q jarvis-kit-automerge <<<\"\$DRY0\" && grep -q jarvis-kit-update.timer <<<\"\$DRY0\" && grep -q 'jarvis-kit-automerge.timer' <<<\"\$DRY1\""
unset HA FA AM ORIGIN CO S BEFORE L HD DRY0 DRY1
