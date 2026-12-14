# shellcheck shell=bash
# Sourced by tests/mac.sh (section 12): jarvis-contribute, how an install that can't push to the kit sends a change back:
# a pull request from the person's own fork, only after their yes, and never with a secret in it. Off until switched
# on (jarvis-ctl set contribute on adds one line to ~/.claude/CLAUDE.md). GitHub is a stand-in here: nothing leaves.
HC=$T/home-contrib; UPB=$T/contrib-upstream.git; FKB=$T/contrib-fork.git; KC=$T/contrib-kit; GHL=$T/contrib-gh.log
mkdir -p "$HC/.local/bin" "$HC/.local/share/jarvis-kit" "$HC/.config/jarvis" "$HC/.claude" "$T/contrib-bin" "$T/contrib-aside"
cp "$KIT/modules/core/home/.local/bin/jarvis-contribute" "$KIT/modules/core/home/.local/bin/jarvis-ctl" "$HC/.local/bin/"
CG() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }
CG init -q --bare "$UPB"; CG init -q --bare "$FKB"; CG init -q "$KC"
mkdir -p "$KC/tests" "$KC/modules"; cp "$KIT/tests/scrub.sh" "$KC/tests/"; echo 'echo hello' > "$KC/modules/tool"
CG -C "$KC" add -A; CG -C "$KC" commit -qm first; CG -C "$KC" branch -M main; CG -C "$KC" remote add origin "$UPB"; CG -C "$KC" push -q -u origin main
echo "KIT_REPO=$KC" > "$HC/.local/share/jarvis-kit/source"
printf '#!/bin/sh\necho "gh $*" >> "%s"\ncase "$1 $2" in "api user") echo sam ;; "pr create") echo https://example.com/pull/7 ;; esac\nexit 0\n' "$GHL" > "$T/contrib-bin/gh"; chmod +x "$T/contrib-bin/gh"
JC() { env HOME="$HC" PATH="$T/contrib-bin:$PATH" GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com \
  JARVIS_CONTRIBUTE_UPSTREAM=acme/kit JARVIS_CONTRIBUTE_FORK_URL="$FKB" "$HC/.local/bin/jarvis-contribute" "$@"; }
JC status > "$T/contrib-none.log" 2>&1; JC send 'Nothing' --yes > "$T/contrib-none2.log" 2>&1
check "contribute: with nothing changed there is nothing to send" "grep -q 'Nothing to send' '$T/contrib-none.log' && grep -q 'Nothing to send' '$T/contrib-none2.log' && [ ! -s '$GHL' ]"
echo 'echo hello, world' > "$KC/modules/tool"; echo 'new' > "$KC/modules/extra"
JC status > "$T/contrib-status.log" 2>&1
check "...status lists the files you changed, new ones too" "grep -q 'modules/tool' '$T/contrib-status.log' && grep -q 'modules/extra' '$T/contrib-status.log'"
JC send "Say hello to the world" < /dev/null > "$T/contrib-ask.log" 2>&1; rc=$?
check "send without a yes and without a terminal sends nothing: exit 4, and it says to ask the person" "[ $rc = 4 ] && grep -q \"person's yes\" '$T/contrib-ask.log' && [ ! -s '$GHL' ] && [ -z \"\$(git -C '$FKB' branch --list)\" ] && [ \"\$(git -C '$KC' rev-parse --abbrev-ref HEAD)\" = main ]"
printf 'k = "sk_live_%s"\n' abcdefghijklmnop1234 > "$KC/modules/leak"
JC send "Say hello to the world" --yes > "$T/contrib-leak.log" 2>&1; rc=$?
check "a change with a key in it is refused before anything leaves" "[ $rc = 1 ] && grep -q 'nothing was sent' '$T/contrib-leak.log' && [ ! -s '$GHL' ] && [ -z \"\$(git -C '$FKB' branch --list)\" ]"
mv "$KC/modules/leak" "$T/contrib-aside/"
JC send "Say hello to the world" --yes > "$T/contrib-send.log" 2>&1; rc=$?
cbr=$(git -C "$FKB" branch --list 'contrib/*' | tr -d ' *' | head -1)
check "with a yes: the change goes to your fork on its own branch and a pull request is opened to the project" "[ $rc = 0 ] && grep -q 'Pull request opened: https://example.com/pull/7' '$T/contrib-send.log' && [ -n '$cbr' ] && git -C '$FKB' show '$cbr:modules/extra' | grep -qx new && grep -q 'pr create --repo acme/kit --base main --head sam:$cbr --title Say hello to the world' '$GHL' && grep -q 'repo fork acme/kit' '$GHL'"
check "...nothing was pushed to the project itself" "[ \"\$(git -C '$UPB' rev-parse main)\" = \"\$(git -C '$KC' rev-parse origin/main)\" ] && [ -z \"\$(git -C '$UPB' branch --list 'contrib/*')\" ]"
check "...and your copy of the kit is back as the project has it, so updates keep arriving; the change stays on its branch" "[ \"\$(git -C '$KC' rev-parse --abbrev-ref HEAD)\" = main ] && [ -z \"\$(git -C '$KC' status --porcelain)\" ] && [ \"\$(git -C '$KC' rev-parse main)\" = \"\$(git -C '$KC' rev-parse origin/main)\" ] && git -C '$KC' show '$cbr:modules/tool' | grep -q 'hello, world'"
echo 'echo again' >> "$KC/modules/tool"; CG -C "$KC" commit -qam "A local commit"
JC send "A committed change" --yes > "$T/contrib-send2.log" 2>&1
check "a change you had already committed is sent the same way, and the kit's branch goes back to the project's" "grep -q 'Pull request opened' '$T/contrib-send2.log' && [ \"\$(git -C '$KC' rev-parse main)\" = \"\$(git -C '$KC' rev-parse origin/main)\" ] && [ \"\$(git -C '$FKB' branch --list 'contrib/a-committed-change*' | wc -l | tr -d ' ')\" = 1 ]"
printf '# my own rules\nBe brief.\n' > "$HC/.claude/CLAUDE.md"
CC() { env HOME="$HC" JARVIS_OS_OVERRIDE=Darwin PATH="$PATHM" FAKE_STATE="$FAKE_STATE" "$HC/.local/bin/jarvis-ctl" "$@"; }
check "the rule for Claude is off until switched on" "! grep -q contribute-rules '$HC/.claude/CLAUDE.md' && [ \"\$(CC status | jq -r .contribute)\" = false ]"
CC set contribute on
check "jarvis-ctl set contribute on adds one line to CLAUDE.md and keeps yours" "grep -qxF '@~/.config/jarvis/contribute-rules.md' '$HC/.claude/CLAUDE.md' && grep -qx 'Be brief.' '$HC/.claude/CLAUDE.md' && [ \"\$(CC status | jq -r .contribute)\" = true ] && grep -qx 'JARVIS_CONTRIBUTE=\"1\"' '$HC/.config/jarvis/kit.env'"
CC set contribute off
check "...and off takes its two lines out again, leaving yours" "! grep -q 'contribute' '$HC/.claude/CLAUDE.md' && grep -qx 'Be brief.' '$HC/.claude/CLAUDE.md' && grep -qx '# my own rules' '$HC/.claude/CLAUDE.md'"
check "the rule tells Claude to ask first and never to answer for the person" "grep -q 'Only after a yes' '$KIT/modules/core/home/.config/jarvis/contribute-rules.md' && grep -q 'never answer the approval yourself' '$KIT/modules/core/home/.config/jarvis/contribute-rules.md'"
